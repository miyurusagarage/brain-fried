using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.WebSockets;
using System.Text;
using System.Threading;
using System.Windows.Threading;

namespace BrainFried;

/// Keeps this egg the same as the one in the service. Without the service it is an egg like any
/// other, and it catches up as soon as the service is back. The same as Link.swift.
sealed class Link
{
    public enum State { None, Off, Lost, On }

    /// Every message gets an answer. Without one for this long, nobody is there.
    const double Patience = 10;

    /// What the service said, on this computer's clock, and the steps it had not heard of yet.
    public Action<Update, List<Step>>? OnUpdate;
    /// The egg to bring along when joining.
    public Func<Pan>? Egg;

    readonly DispatcherTimer retry = new();
    readonly List<(Message Message, double At)> unheard = new();
    readonly Queue<string> outbox = new();
    Invite? invite = Invite.Read(Saved.Text("invite"));
    ClientWebSocket? socket;
    bool isOn, isSending;
    double wait = 1;
    int number;
    /// The message that brought the egg. Until it is heard, the service knows an older one.
    int hello;

    public Link() => retry.Tick += (_, _) => Connect();

    public State Now => invite == null ? State.None : Saved.Text("shareOff") != null ? State.Off : isOn ? State.On : State.Lost;

    /// Made up, so the service can tell two computers apart but not which they are.
    static string Computer
    {
        get
        {
            if (Saved.Text("computer") is { } id) return id;
            Saved.Set("computer", id = Guid.NewGuid().ToString());
            return id;
        }
    }

    public void Join(Invite to)
    {
        invite = to;
        Saved.Set("invite", to.Url);
        Turn(true);
    }

    public void Turn(bool on)
    {
        Saved.Set("shareOff", on ? null : "yes");
        Drop();
        wait = 1;
        Connect();
    }

    /// Names mean nothing to anybody else, and stay as they are when nobody else is told.
    public Step Hide(Step step) => invite == null || Now == State.Off ? step : invite.Hide(step, Computer);

    /// Tells the service about something already hidden, or that somebody is still here.
    public void Send(double idle, Step? step = null)
    {
        if (socket == null) return;
        if (unheard.Count > 0 && Senses.Now - unheard[0].At > Patience) Fail();
        else Write(new Message(number + 1, idle, step));
    }

    public async void Connect()
    {
        if (invite == null || Now == State.Off || socket != null) return;
        retry.Stop();
        var mine = socket = new ClientWebSocket();
        mine.Options.SetRequestHeader("Authorization", "Bearer " + invite.Password);
        mine.Options.SetRequestHeader("Egg-Computer", Computer);
        mine.Options.SetRequestHeader("Egg-Kind", "PC");
        hello = number + 1;
        Write(new Message(hello, egg: Egg?.Invoke()));
        try
        {
            using (var patience = new CancellationTokenSource(TimeSpan.FromSeconds(Patience))) await mine.ConnectAsync(invite.Address, patience.Token);
            Pump();
            var (part, whole) = (new byte[8192], new MemoryStream());
            while (mine == socket)
            {
                var got = await mine.ReceiveAsync(new ArraySegment<byte>(part), CancellationToken.None);
                if (got.MessageType != WebSocketMessageType.Text || whole.Length > 1 << 20) break;
                whole.Write(part, 0, got.Count);
                if (!got.EndOfMessage) continue;
                var text = Encoding.UTF8.GetString(whole.ToArray());
                whole.SetLength(0);
                if (mine == socket) Hear(text);
            }
        }
        catch (Exception error) when (IsGone(error)) { }
        if (mine == socket) Fail();
    }

    static bool IsGone(Exception error) => error is WebSocketException or OperationCanceledException or ObjectDisposedException or IOException or InvalidOperationException;

    void Hear(string text)
    {
        Update update;
        try { update = Update.Read(text, Senses.Now); }
        catch (Exception error) when (error is FormatException or OverflowException) { return; }
        if (update.Heard < hello) return;
        unheard.RemoveAll(m => m.Message.Number <= update.Heard);
        (isOn, wait) = (true, 1);
        OnUpdate?.Invoke(update, unheard.Where(m => m.Message.Step != null).Select(m => m.Message.Step!.Value).ToList());
    }

    void Write(Message message)
    {
        number = message.Number;
        unheard.Add((message, Senses.Now));
        outbox.Enqueue(message.Write());
        Pump();
    }

    /// One at a time, in order.
    async void Pump()
    {
        if (isSending || socket is not { State: WebSocketState.Open } mine) return;
        isSending = true;
        try
        {
            while (mine == socket && outbox.Count > 0)
                await mine.SendAsync(new ArraySegment<byte>(Encoding.UTF8.GetBytes(outbox.Dequeue())), WebSocketMessageType.Text, true, CancellationToken.None);
        }
        // It shows up when receiving, too.
        catch (Exception error) when (IsGone(error)) { }
        isSending = false;
        // A new connection may have been waiting for this one to let go.
        if (mine != socket) Pump();
    }

    void Drop()
    {
        retry.Stop();
        var old = socket;
        (socket, isOn) = (null, false);
        unheard.Clear();
        outbox.Clear();
        old?.Abort();
        old?.Dispose();
    }

    /// Tries again, less and less often.
    void Fail()
    {
        Drop();
        retry.Interval = TimeSpan.FromSeconds(wait);
        retry.Start();
        wait = Math.Min(60, wait * 2);
    }
}
