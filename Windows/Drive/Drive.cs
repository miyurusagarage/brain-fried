using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.WebSockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Automation;
using BrainFried;
using Microsoft.Win32;

// Drive.exe <BrainFriedSetup.exe> <folder for pictures>

static class Drive
{
    const string Key = "Brain-Fried_Brain-Fried_Brain-Fried_Brain-F";
    static int failed;
    static string shots = "";

    static void Check(bool good, string what)
    {
        Console.WriteLine((good ? "✔ " : "✘ ") + what);
        if (!good) failed++;
    }

    static bool Wait(double seconds, Func<bool> until)
    {
        for (var clock = Stopwatch.StartNew(); clock.Elapsed.TotalSeconds < seconds; Thread.Sleep(50)) if (until()) return true;
        return until();
    }

    static int Main(string[] arguments)
    {
        Console.OutputEncoding = Encoding.UTF8;
        var setup = Path.GetFullPath(arguments[0]);
        var home = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\Brain Fried");
        var app = Path.Combine(home, "BrainFried.exe");
        var shortcut = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Brain Fried.lnk");
        shots = Directory.CreateDirectory(arguments[1]).FullName;
        var service = new Service();
        Process? egg = null;
        try
        {
            Process.Start(setup);
            Check(Wait(20, () => Title().Contains("Brain Fried")), "the installer opens: " + Title());
            Thread.Sleep(1000);
            Shoot("0-install");
            Press(0x0D);
            Check(Wait(30, () => File.Exists(app) && File.Exists(shortcut)), "one press installs it");
            Thread.Sleep(2500);
            Shoot("0-installed");
            Press(0x0D);
            var at = default(Native.Rect);
            Check(Wait(12, () => (at = Icon()).Width > 0), "and another opens it");
            egg = Process.GetProcessesByName("BrainFried").Single();
            Check(Wait(8, () => Native.FindWindow(null, "Brain Fried") != IntPtr.Zero), "it says hello");
            Thread.Sleep(900);
            Shoot("1-hello");
            at = Icon();
            Check(!IsHidden(at), "and isn't hidden behind the arrow");
            Check(at.Width > 0, $"the egg is by the clock, {at.Width} pixels wide");

            Process.Start(app, "https://example.com/")!.WaitForExit(5000);
            Process.Start(app, $"brainfried://localhost:{Service.Port}/#{Key}")!.WaitForExit(5000);
            Thread.Sleep(1200);
            Shoot("2-ask");
            Check(service.Computers == 0, "nothing is sent before the answer");
            Press(0x0D);
            Check(Wait(8, () => service.Computers == 1 && service.Heard.Any()), "it joins the service");
            Check(service.Rejected == null, "with the right password " + service.Rejected);

            // Typing in apps, and going between tabs.
            var notepad = Process.Start("notepad.exe")!;
            Thread.Sleep(2500);
            BringUp("notepad");
            Type(6);
            var first = service.Last();
            Check(first is { Window: not 0 } && first.Value.App.Length == 12, $"typing is noticed, without the app's name: {first?.App}");
            var chrome = Find(@"Google\Chrome\Application\chrome.exe");
            var edge = Find(@"Microsoft\Edge\Application\msedge.exe");
            foreach (var (name, browser) in new[] { ("Chrome", chrome), ("Edge", edge) })
            {
                if (browser == null) { Check(false, name + " is here"); continue; }
                var folder = Path.Combine(Path.GetTempPath(), "drive-" + name);
                Process.Start(browser, $"--no-first-run --no-default-browser-check --user-data-dir=\"{folder}\" --window-size=1100,700 about:blank");
                Thread.Sleep(7000);
                BringUp(Path.GetFileNameWithoutExtension(browser));
                Type(6);
                var one = service.Last();
                Press(0x54, 0x11);
                Thread.Sleep(1500);
                Type(6);
                var two = service.Last();
                Press(0x31, 0x11);
                Thread.Sleep(1500);
                Type(6);
                var back = service.Last();
                Check(one?.App != first?.App, $"{name} is another app");
                Check(one?.Tab != 0 && two?.Tab != 0 && one?.Tab != two?.Tab, $"{name}'s second tab is another tab");
                Check(back?.Tab == one?.Tab && back?.Window == one?.Window, $"{name}'s first tab is still the first");
            }
            Process.Start("wt.exe", "-w drive cmd /k title \u2733 Fixing things");
            Thread.Sleep(6000);
            BringUp("WindowsTerminal", "Fixing");
            Type(6);
            var chat = service.Last();
            Press(0x54, 0x11, 0x10);
            Thread.Sleep(4000);
            Type(6);
            var shell = service.Last();
            Console.WriteLine($"  the agent: {Tell(chat)}\n  the shell: {Tell(shell)}");
            if (!(chat?.Agent < 0)) Describe();
            Check(chat?.Agent < 0, "an agent in the terminal is someone to talk to");
            Check(chat?.Tab != 0 && shell?.Tab != 0 && chat?.Tab != shell?.Tab && chat?.Window == shell?.Window, "a terminal tab is a tab");
            Shoot("3-terminal");
            Check(service.Looks.Sum(l => l.Keys) is >= 50 and <= 75, $"it counts keys: {service.Looks.Sum(l => l.Keys)} of about 60");
            Check(service.Pan.Hops > 2, $"{service.Pan.Hops} switches, heat {service.Pan.Heat:0}");

            service.Cut();
            Check(Wait(5, () => service.Computers == 0) && Wait(45, () => service.Computers == 1), "it comes back when the line drops");

            // The card, and poking.
            Click(Middle(at = Icon()));
            Thread.Sleep(320);
            Shoot("4-leap");
            Thread.Sleep(1700);
            Shoot("4-open");
            var card = AutomationElement.RootElement.FindFirst(TreeScope.Children, new PropertyCondition(AutomationElement.NameProperty, "Brain Fried"));
            Check(card != null, "the card is open");
            var box = card!.Current.BoundingRectangle;
            var scale = Native.GetDpiForWindow(new IntPtr(card.Current.NativeWindowHandle)) / 96.0;
            var middle = new Point((int)(box.Left + (44 + 150 - 8) * scale), (int)(box.Top + (44 + 2 + 84) * scale));
            for (var i = 0; i < 9 && (i == 0 || service.Pan.Heat < 60); i++) { Click(middle); Thread.Sleep(300); }
            Check(service.Pokes >= 1, $"poking the egg hurts: heat {service.Pan.Heat:0}");
            Thread.Sleep(1500);
            Shoot("5-hot");
            for (var i = 0; i < 9 && service.Pan.Heat < 88; i++) { Click(middle); Thread.Sleep(300); }
            Click(new Point(300, 300));
            Thread.Sleep(2500);
            Check(AutomationElement.RootElement.FindFirst(TreeScope.Children, new PropertyCondition(AutomationElement.NameProperty, "Brain Fried")) == null, "clicking elsewhere closes the card");
            Shoot("6-haze");

            // Burning. Clicks and typing still get through.
            service.Heat(100);
            Thread.Sleep(3800);
            Shoot("7-fried");
            Check(Load(egg, 4) is var hot && hot < 6, $"burning takes {hot:0.0}% of a core");
            Thread.Sleep(500);
            Shoot("8-still-fried");
            Check(SomethingUnder(new Point(400, 400)) != egg.Id, "the smoke lets clicks through");
            Click(Middle(Icon()));
            Check(Wait(5, () => !service.Pan.Fried), "clicking the egg clears the smoke");
            Thread.Sleep(2600);
            Shoot("9-after");

            // Calm costs nothing.
            service.Heat(0);
            Thread.Sleep(7000);
            Check(Load(egg, 20) is var calm && calm < 0.6, $"a calm egg takes {calm:0.00}% of a core");
            egg.Refresh();
            Check(egg.PrivateMemorySize64 < 150e6, $"and {egg.PrivateMemorySize64 / 1e6:0} MB of its own memory");

            Click(Middle(Icon()));
            Thread.Sleep(1500);
            var quit = AutomationElement.RootElement.FindFirst(TreeScope.Children, new PropertyCondition(AutomationElement.NameProperty, "Brain Fried"))
                ?.FindFirst(TreeScope.Descendants, new PropertyCondition(AutomationElement.NameProperty, "Quit"));
            Check(quit != null, "there is a quit button");
            (quit?.GetCurrentPattern(InvokePattern.Pattern) as InvokePattern)?.Invoke();
            Check(egg.WaitForExit(4000) && Wait(5, () => service.Computers == 0), "and it quits");
            egg = Process.Start(app)!;
            Check(Wait(12, () => service.Computers == 1), "it still shares after a restart");

            Process.Start(setup, "/VERYSILENT /SUPPRESSMSGBOXES")!.WaitForExit(60000);
            Check(egg.HasExited && egg.ExitCode == 0 && Wait(5, () => service.Computers == 0), "an update closes it politely");
            egg = Process.Start(app)!;
            Check(Wait(12, () => service.Computers == 1), "and it still shares after that");

            Process.Start(Path.Combine(home, "unins000.exe"), "/VERYSILENT /SUPPRESSMSGBOXES");
            Check(Wait(30, () => !File.Exists(app) && !File.Exists(shortcut)) && egg.HasExited && egg.ExitCode == 0, "uninstalling closes it and takes it away");
            Check(Wait(10, () => !Directory.Exists(home)), "with its folder");
            foreach (var key in new[] { @"Software\Brain Fried", @"Software\Classes\brainfried" })
                Check(Wait(5, () => Registry.CurrentUser.OpenSubKey(key) == null), "and " + key);
        }
        catch (Exception error)
        {
            Check(false, error.ToString());
            Shoot("error");
        }
        finally { if (egg is { HasExited: false }) egg.Kill(); }
        foreach (var problem in service.Problems) Check(false, problem);
        Console.WriteLine(failed == 0 ? "All good" : failed + " failed");
        return failed == 0 ? 0 : 1;
    }

    static string? Find(string app) => new[] { Environment.SpecialFolder.ProgramFiles, Environment.SpecialFolder.ProgramFilesX86 }
        .Select(folder => Path.Combine(Environment.GetFolderPath(folder), app)).FirstOrDefault(File.Exists);

    static Native.Rect Icon()
    {
        var id = new Native.IconId { Size = Marshal.SizeOf<Native.IconId>(), Window = Native.FindWindow(null, "Brain Fried ear"), Id = 1 };
        Native.Shell_NotifyIconGetRect(ref id, out var at);
        return at;
    }

    /// Windows gives the place of the arrow for an icon that is behind it, and that has no yolk.
    static bool IsHidden(Native.Rect at)
    {
        using var picture = new Bitmap(at.Width, at.Height);
        using (var to = Graphics.FromImage(picture)) to.CopyFromScreen(at.Left, at.Top, 0, 0, picture.Size);
        var yolk = 0;
        for (var x = 0; x < picture.Width; x++) for (var y = 0; y < picture.Height; y++) if (picture.GetPixel(x, y) is { R: > 200, G: > 130, B: < 110 }) yolk++;
        return yolk < 10;
    }

    /// What Windows says about the window in front, for when it isn't noticed.
    static void Describe()
    {
        var window = GetForegroundWindow();
        Native.GetWindowThreadProcessId(window, out var process);
        var root = Native.GetAncestor(window, 3);
        Console.WriteLine($"  in front: {Native.ClassOf(window)}, of {Process.GetProcessById(process).ProcessName}, belongs to {Native.ClassOf(root)}");
        var left = 60;
        void Tell(AutomationElement element, int depth)
        {
            for (var child = TreeWalker.ControlViewWalker.GetFirstChild(element); child != null && left-- > 0 && depth < 9; child = TreeWalker.ControlViewWalker.GetNextSibling(child))
            {
                var picked = child.GetCurrentPropertyValue(SelectionItemPattern.IsSelectedProperty);
                Console.WriteLine($"  {new string(' ', depth * 2)}{child.Current.ControlType.ProgrammaticName} {child.Current.ClassName} {picked}");
                Tell(child, depth + 1);
            }
        }
        Tell(AutomationElement.FromHandle(window), 1);
    }

    /// Windows sometimes only lets a new window blink in the taskbar.
    static void BringUp(string program, string titled = "")
    {
        bool IsUp()
        {
            Native.GetWindowThreadProcessId(GetForegroundWindow(), out var process);
            return process != 0 && Process.GetProcessById(process).ProcessName.Equals(program, StringComparison.OrdinalIgnoreCase) && Title().Contains(titled);
        }
        if (Wait(3, IsUp)) return;
        foreach (var process in Process.GetProcessesByName(program).Where(p => p.MainWindowHandle != IntPtr.Zero && p.MainWindowTitle.Contains(titled)))
        {
            // It lets whoever has just been typed at choose. F24 does nothing anywhere.
            Press(0x87);
            SetForegroundWindow(process.MainWindowHandle);
        }
        if (!Wait(3, IsUp)) Console.WriteLine($"  {program} stays behind {Title()}");
        Thread.Sleep(1500);
    }

    static string Title()
    {
        var title = new StringBuilder(200);
        Native.GetWindowText(GetForegroundWindow(), title, 200);
        return title.ToString();
    }

    static string Tell(Place? at) => at is { } place ? $"{place.App} window {place.Window} tab {place.Tab} agent {place.Agent}" : "nowhere";

    static Point Middle(Native.Rect at) => new((at.Left + at.Right) / 2, (at.Top + at.Bottom) / 2);

    /// Per cent of one core, over a while.
    static double Load(Process process, double seconds)
    {
        process.Refresh();
        var before = process.TotalProcessorTime;
        Thread.Sleep((int)(seconds * 1000));
        process.Refresh();
        return (process.TotalProcessorTime - before).TotalSeconds / seconds * 100;
    }

    static void Shoot(string name)
    {
        var (wide, high) = (GetSystemMetrics(0), GetSystemMetrics(1));
        using var picture = new Bitmap(wide, high);
        using (var to = Graphics.FromImage(picture)) to.CopyFromScreen(0, 0, 0, 0, picture.Size);
        picture.Save(Path.Combine(shots, name + ".png"), ImageFormat.Png);
    }

    static void Type(int count)
    {
        for (var i = 0; i < count; i++) { Press(0x41); Thread.Sleep(60); }
        Thread.Sleep(1800);
    }

    static void Press(ushort key, params ushort[] with)
    {
        void One(ushort code, uint up) => SendInput(1, new[] { new Input { Kind = 1, Key = code, KeyFlags = up } }, Marshal.SizeOf<Input>());
        foreach (var held in with) One(held, 0);
        One(key, 0);
        One(key, 2);
        foreach (var held in with) One(held, 2);
    }

    static void Click(Point at)
    {
        SetCursorPos(at.X, at.Y);
        Thread.Sleep(120);
        foreach (var flag in new uint[] { 2, 4 })
        {
            SendInput(1, new[] { new Input { MouseFlags = flag } }, Marshal.SizeOf<Input>());
            Thread.Sleep(40);
        }
    }

    static int SomethingUnder(Point at)
    {
        Native.GetWindowThreadProcessId(WindowFromPoint(at), out var process);
        return process;
    }

    // The mouse's and the keyboard's share the same bytes.
    [StructLayout(LayoutKind.Explicit, Size = 40)]
    struct Input
    {
        [FieldOffset(0)] public uint Kind;
        [FieldOffset(8)] public ushort Key;
        [FieldOffset(12)] public uint KeyFlags;
        [FieldOffset(20)] public uint MouseFlags;
    }

    [DllImport("user32")] static extern uint SendInput(uint count, Input[] inputs, int size);
    [DllImport("user32")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32")] static extern IntPtr WindowFromPoint(Point at);
    [DllImport("user32")] static extern int GetSystemMetrics(int index);
    [DllImport("user32")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32")] static extern bool SetForegroundWindow(IntPtr window);
}

/// Stands in for the service, for one computer.
sealed class Service
{
    public const int Port = 8765;
    static readonly Stopwatch Clock = Stopwatch.StartNew();
    static double Now => 5e8 + Clock.Elapsed.TotalSeconds;

    readonly HttpListener listener = new();
    readonly SemaphoreSlim turn = new(1);
    WebSocket? socket;
    int heard;

    public Pan Pan = new(Now);
    public volatile int Computers, Pokes;
    public string? Rejected;
    public readonly List<string> Heard = new(), Problems = new();
    readonly List<Step> steps = new();

    public Service()
    {
        listener.Prefixes.Add($"http://localhost:{Port}/");
        listener.Start();
        Task.Run(Serve);
    }

    public List<Step> Looks { get { lock (steps) return steps.Where(s => s.Kind == StepKind.Look).ToList(); } }
    /// Where something was typed last.
    public Place? Last() => Looks.LastOrDefault(l => l.Keys > 0) is { Keys: > 0 } step ? step.At : null;

    public void Heat(double heat)
    {
        Pan = new Pan(Now, Math.Min(99.9, heat));
        if (heat >= 100) Pan.Poke();
        Tell().Wait();
    }

    public void Cut() => socket?.Abort();

    async Task Serve()
    {
        var invite = Invite.Read($"brainfried://localhost:{Port}/#Brain-Fried_Brain-Fried_Brain-Fried_Brain-F")!;
        while (true)
        {
            var visit = await listener.GetContextAsync();
            if (visit.Request.Headers["Authorization"] != "Bearer " + invite.Password || visit.Request.Headers["Egg-Kind"] != "PC" || !Guid.TryParse(visit.Request.Headers["Egg-Computer"], out _))
                Rejected = "but " + visit.Request.Headers;
            socket = (await visit.AcceptWebSocketAsync(null)).WebSocket;
            Computers++;
            try
            {
                var part = new byte[65536];
                while (socket.State == WebSocketState.Open)
                {
                    var got = await socket.ReceiveAsync(new ArraySegment<byte>(part), CancellationToken.None);
                    if (got.MessageType != WebSocketMessageType.Text) break;
                    Take(Encoding.UTF8.GetString(part, 0, got.Count));
                    await Tell();
                }
            }
            catch (Exception error) when (error is WebSocketException or OperationCanceledException or ObjectDisposedException or HttpListenerException) { }
            catch (Exception error) { Problems.Add(error.ToString()); }
            Computers--;
        }
    }

    void Take(string text)
    {
        Heard.Add(text);
        var message = Json.Read(text);
        heard = (int)message["number"].Number;
        if (message.Has("egg")) Pan.From(message["egg"]);
        if (message.Has("idle")) Pan.Tick(message["idle"].Number, Now);
        if (!message.Has("step")) return;
        var step = Step.From(message["step"]);
        lock (steps) steps.Add(step);
        if (step.Kind == StepKind.Poke) Pokes++;
        Pan.Take(step, Now);
    }

    async Task Tell()
    {
        if (socket is not { State: WebSocketState.Open }) return;
        var others = new List<object?> { new Dictionary<string, object?> { ["kind"] = "Mac", ["touched"] = Now - 500 } };
        var text = Json.Write(new Dictionary<string, object?> { ["pan"] = Pan.ToJson(), ["now"] = Now, ["heard"] = heard, ["others"] = others });
        await turn.WaitAsync();
        try { await socket.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(text)), WebSocketMessageType.Text, true, CancellationToken.None); }
        finally { turn.Release(); }
    }
}
