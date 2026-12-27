using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Media;
using System.Threading;
using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;

namespace BrainFried;

/// Listens for what somebody does, cooks the egg with it, and talks back. The same as App.swift.
sealed class App
{
    /// How slowly a calm egg checks in.
    static readonly TimeSpan Calm = TimeSpan.FromSeconds(5), Soon = TimeSpan.FromSeconds(1);
    const double Quiet = 12;
    /// What the installer says when it needs the app closed. An invite from a page always starts
    /// with brainfried:, so no page can say it.
    const string Leave = "quit";
    static readonly string Path = System.Reflection.Assembly.GetExecutingAssembly().Location;

    readonly Senses senses = new();
    readonly Spots spots = new();
    readonly Link link = new();
    readonly Tray tray = new();
    readonly Smoke smoke = new();
    readonly Kitchen kitchen = new();
    readonly Drop drop = new(), speech = new();
    readonly DispatcherTimer timer = new(DispatcherPriority.Normal);
    readonly Dictionary<string, (ImageSource?, Color)> looks = new();
    readonly Dictionary<string, string> paths = new();
    readonly Native.WinEvent watch;

    Pan pan = new(Senses.Now);
    readonly Trace trace = new(Senses.Now);
    /// The other computers with this egg.
    List<(string Kind, double Touched)> others = new();
    /// Where they were last seen on this computer, and the same as the rules know it.
    Place? seen, here;
    Front? front;
    Card? card;
    DispatcherTimer? spoken;
    double ticked = double.NegativeInfinity, spoke = double.NegativeInfinity, closed = double.NegativeInfinity;
    bool leaning, isAsking;
    (int, Stage, int, int) icon = (-1, Stage.Fresh, 0, 0);

    static double Now => Senses.Now;

    [STAThread]
    static void Main(string[] arguments)
    {
        using var only = new Mutex(true, @"Local\Brain Fried", out var isFirst);
        var visit = arguments.FirstOrDefault() ?? "";
        if (!isFirst)
        {
            Tray.Visit(visit);
            return;
        }
        if (visit == Leave) return;
        var windows = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        new App().Start(visit);
        windows.Run();
    }

    App() => watch = (_, _, _, _, _, _, _) => FrontChanged();

    void Start(string visit)
    {
        Saved.WelcomeInvites(Path);
        tray.OnKey = Feel;
        tray.OnPress = Press;
        tray.OnVisit = Visit;
        // Told whenever another window comes to the front, except its own.
        Native.SetWinEventHook(3, 3, IntPtr.Zero, watch, 0, 0, 2);
        SystemEvents.PowerModeChanged += (_, change) => { if (change.Mode == PowerModes.Resume) timer.Dispatcher.BeginInvoke(new Action(link.Connect)); };
        SystemEvents.DisplaySettingsChanged += (_, _) => timer.Dispatcher.BeginInvoke(new Action(smoke.Remove));
        timer.Tick += (_, _) => Tick();
        link.Egg = () => pan;
        link.OnUpdate = Hear;
        link.Connect();
        kitchen.Look = Look;
        if (senses.Look() is { } app) Hop(app);
        Tick();
        FindPlace(20);
        if (visit != "") Visit(visit);
    }

    /// Windows writes down where the icon goes a moment after it first shows up.
    void FindPlace(int tries) => Later.Do(0.5, () =>
    {
        if (!Saved.ShowIcon(Path) && tries > 0) FindPlace(tries - 1);
        else if (Saved.Text("met") == null)
        {
            Saved.Set("met", "yes");
            Later.Do(0.8, () => { if (!drop.IsOpen && !isAsking) Say("I’m your brain. Click me."); });
        }
    });

    // MARK: Signals

    void FrontChanged()
    {
        // Whatever was typed until now was typed in the window being left.
        var hands = Take();
        if (hands.Keys > 0 && seen is { } last) See(last, hands.Keys);
        if (senses.Look() is not { } app) return;
        Hop(app);
        Tick();
    }

    void Hop(Front app)
    {
        Go(app);
        LookAt(app, null);
    }

    void Go(Front app)
    {
        front = app;
        paths[app.Name] = app.Path;
    }

    /// A key went down or up. A calm egg would only notice in a while, and by then they may be in
    /// another tab.
    void Feel()
    {
        senses.Feel();
        if (timer.Interval > Soon) timer.Interval = Soon;
    }

    Hands Take()
    {
        var hands = senses.Take();
        trace.Add(Senses.Idle < 60 ? here : null, hands, Now);
        return hands;
    }

    /// Goes to wherever the person is in the front app. `hands` is what they did since the last
    /// look, or nothing if they only just got here.
    async void LookAt(Front app, Hands? hands)
    {
        var place = new Place(app.Name, app.Id);
        var keys = hands?.Keys ?? 0;
        var kind = Spots.KindOf(app);
        if (kind == Kind.Chats) place.Agent = spots.Chat(app, hands?.CouldSwitch ?? true);
        else if (kind != Kind.Plain && app.Id != 0)
        {
            place.Tab = await spots.Tab(app.Window, Now);
            // They may have left while the app was thinking.
            if (front != app) return;
            // Each terminal tab with an agent in it is a chat with one.
            if (kind == Kind.Terminal && Spots.HasAgent(app)) place.Agent = -(int)(app.Id * 31 % 1_000_000 * 1000 + place.Tab) - 1;
        }
        See(place, keys);
    }

    /// Once a second while there is heat, and every five when there is none.
    void Tick()
    {
        var hands = Take();
        // Windows doesn't always tell when a window that is still opening comes to the front.
        if (hands != default && senses.Look() is { } now && now.Window != front?.Window) Go(now);
        // Only hands can change the tab, so there is no need to look otherwise.
        if (hands != default && front is { } app) LookAt(app, hands);
        // Moving the mouse is not a step, but it is somebody.
        else if (Senses.Idle < Now - ticked) link.Send(Senses.Idle);
        ticked = Now;
        leaning = !leaning;
        Change(() => pan.Tick(Idle, Now));

        timer.Stop();
        timer.Interval = pan.IsCalm && !drop.IsOpen ? Calm : Soon;
        timer.Start();
    }

    // MARK: One egg, several computers

    /// Seconds since any of their computers was touched, and whether this was the last one.
    double Idle => others.Aggregate(Senses.Idle, (idle, other) => Math.Min(idle, Now - other.Touched));
    bool IsHere => Senses.Idle <= Idle;

    void See(Place place, int keys)
    {
        seen = place;
        Act(Step.Look(place, keys));
    }

    /// Something they did on this computer. It counts at once, and the others hear of it.
    void Act(Step step)
    {
        var hidden = link.Hide(step);
        link.Send(Senses.Idle, hidden);
        Change(() =>
        {
            pan.Tick(Idle, Now);
            pan.Take(hidden, Now);
        });
        if (step.Kind == StepKind.Poke) return;
        here = pan.Place;
        if (here is { } place && seen is { } known) here = place with { App = known.App };
    }

    /// The service knows best, except about what it has not heard yet.
    void Hear(Update update, List<Step> unheard)
    {
        var wasCalm = pan.IsCalm;
        others = update.Others;
        Change(() =>
        {
            pan = update.Pan;
            foreach (var step in unheard) pan.Take(step, Now);
        });
        if (wasCalm && !pan.IsCalm) Tick();
    }

    /// Someone opened the app again, or an invite. A page could do that too, so it always asks.
    void Visit(string with)
    {
        if (with == Leave)
        {
            Quit();
            return;
        }
        if (Invite.Read(with) is not { } invite)
        {
            if (!drop.IsOpen) Press();
            return;
        }
        if (isAsking) return;
        isAsking = true;
        // Whoever sent it is waiting for an answer.
        timer.Dispatcher.BeginInvoke(new Action(() =>
        {
            Shut();
            var yes = Ask.ToShare(invite.Host);
            isAsking = false;
            if (!yes) return;
            link.Join(invite);
            Say("Every kitchen. One egg.");
        }));
    }

    void PressShare()
    {
        var on = link.Now == Link.State.Off;
        link.Turn(on);
        if (!on) others.Clear();
        Say(on ? "Every kitchen. One egg." : "Just this one, then.");
        Draw();
    }

    // MARK: Reactions

    void Change(Action step)
    {
        var (stage, fried, hops, heat) = (pan.Stage, pan.Fried, pan.Hops, pan.Heat);
        step();
        if (pan.Fried && !fried) Burn();
        // Only the computer they are at talks to them.
        if (!IsHere) { }
        else if (fried && !pan.Fried) Say(pan.Heat == 0 ? "Fresh egg. Be nice." : "Window’s open. Behave.");
        else if (pan.Stage > stage && pan.Stage < Stage.Fried) Say(pan.Stage switch { Stage.Warm => "Bit warm in here.", Stage.Sizzling => "I can hear myself.", _ => "I SMELL TOAST" });
        else if (pan.Hops > hops && pan.Heat > heat && !pan.Fried && Now - spoke > Quiet)
        {
            var lines = new[]
            {
                pan.Agents >= 3 ? $"{pan.Agents} agents. One you." : $"{here?.App ?? "That"}? Really?",
                pan.Lasted < 20 ? $"That lasted {Math.Max(1, (int)pan.Lasted)} seconds." : "You were doing something.",
                $"{pan.InPlay} things on the go.", "Pick one. Any one.",
            };
            Say(lines[pan.Hops % lines.Length]);
        }
        Draw();
        smoke.Show(pan, BurntToday);
    }

    void Draw()
    {
        var pixels = Tray.Pixels;
        if (card != null)
        {
            (kitchen.Pan, kitchen.Burnt, kitchen.Trace, kitchen.Share, kitchen.Others) = (pan, BurntToday, trace, link.Now, others.Count);
            kitchen.Pattern = trace.Pattern(pan, Now);
            card.Show();
            // The egg has left its place and is in the card.
            if (icon.Item1 != -2) tray.Show(Art.EmptyIcon(pixels), "Brain Fried");
            icon = (-2, Stage.Fresh, 0, 0);
            return;
        }
        // It fidgets once a second when it is hot, and holds still when it is not.
        var lean = pan.Stage is Stage.Sizzling or Stage.Crispy ? leaning ? 1 : -1 : 0;
        var look = ((int)(pan.Heat / 2), pan.Stage, lean, pixels);
        if (look == icon) return;
        icon = look;
        var (state, advice) = Kitchen.Words(pan.Stage);
        tray.Show(Art.Icon(pan.Heat / 100, pan.Stage, lean, pixels), $"{state}. {advice}");
    }

    (ImageSource? Icon, Color Tint) Look(string app)
    {
        if (looks.TryGetValue(app, out var look)) return look;
        return looks[app] = paths.TryGetValue(app, out var path) ? Art.Look(path) : (null, Colors.White);
    }

    /// In the card if it is open, else in a bubble by the clock.
    void Say(string line)
    {
        spoke = Now;
        spoken?.Stop();
        if (card != null)
        {
            kitchen.Line = line;
            card.Show();
        }
        else speech.Open(Speech.SizeOf(line), tray.Place, landing => Speech.Make(line, landing));
        spoken = Later.Do(card != null ? 1.6 : 4, () =>
        {
            kitchen.Line = null;
            card?.Show();
            speech.Close();
        });
    }

    static string Today => DateTime.Now.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
    static int BurntToday => Saved.Text("burntOn") == Today && int.TryParse(Saved.Text("burnt"), out var burnt) ? burnt : 0;

    void Burn()
    {
        Saved.Set("burnt", (BurntToday + 1).ToString());
        Saved.Set("burntOn", Today);
        speech.Close();
        Shut();
        if (IsHere) Alarm.Chirp();
    }

    void Poke()
    {
        if (!pan.Fried) Say("Ow.");
        card?.Jolt();
        Act(Step.Poke);
        Tick();
    }

    // MARK: By the clock

    /// Opens or closes the card, or opens a window when it is burning.
    void Press()
    {
        if (pan.Fried)
        {
            Poke();
            return;
        }
        // The same click may already have closed it from outside.
        if (drop.IsOpen || Now - closed < 0.4)
        {
            Shut();
            return;
        }
        speech.Close();
        kitchen.Line = null;
        (kitchen.Pan, kitchen.Burnt, kitchen.Trace, kitchen.Share, kitchen.Others) = (pan, BurntToday, trace, link.Now, others.Count);
        kitchen.Pattern = trace.Pattern(pan, Now);
        drop.Open(Card.Size, tray.Place, landing =>
        {
            card = new Card(kitchen, landing, Poke, PressShare, Quit);
            return (card, card.Open, card.Close);
        }, Shut);
        Tick();
    }

    void Shut()
    {
        if (!drop.IsOpen) return;
        closed = Now;
        // The icon returns as the egg lands back in it.
        drop.Close(() =>
        {
            card = null;
            Draw();
        });
    }

    void Quit()
    {
        tray.Hide();
        smoke.Remove();
        Application.Current.Shutdown();
    }
}

/// Three quiet smoke-alarm chirps, made on the spot.
static class Alarm
{
    public static void Chirp()
    {
        const int rate = 22_050;
        var samples = Enumerable.Range(0, rate * 6 / 10).Select(i =>
        {
            var t = (double)i / rate;
            return t % 0.22 < 0.12 ? (byte)((int)(t * 6200) % 2 == 0 ? 134 : 122) : (byte)128;
        }).ToArray();
        var sound = new MemoryStream();
        var to = new BinaryWriter(sound);
        to.Write("RIFF".ToCharArray());
        to.Write(36 + samples.Length);
        to.Write("WAVEfmt ".ToCharArray());
        to.Write(16);
        to.Write((short)1);
        to.Write((short)1);
        to.Write(rate);
        to.Write(rate);
        to.Write((short)1);
        to.Write((short)8);
        to.Write("data".ToCharArray());
        to.Write(samples.Length);
        to.Write(samples);
        sound.Position = 0;
        new SoundPlayer(sound).Play();
    }
}
