using System;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;

namespace BrainFried;

/// Where a drop starts and lands, measured from the top left of its window.
record struct Landing(Point Icon, Rect Card);

/// A window that springs out of the egg's place by the clock and shrinks back into it. It
/// exists only while open, so a closed one costs nothing.
sealed class Drop
{
    const double Margin = 44, Gap = 12;

    Window? window;
    UIElement? content;
    Action close = () => { };
    public bool IsOpen { get; private set; }

    /// `onLeave` is for a card that takes the keyboard. Without it, it ignores the mouse too.
    public void Open(Size size, Native.Rect icon, Func<Landing, (UIElement Content, Action Open, Action Close)> make, Action? onLeave = null)
    {
        window?.Close();
        var (screen, scale) = Native.ScreenAt(icon);
        double Down(double pixels) => pixels / scale;
        var work = new Rect(Down(screen.Work.Left), Down(screen.Work.Top), Down(screen.Work.Width), Down(screen.Work.Height));
        var from = new Point(Down((icon.Left + icon.Right) / 2.0), Down((icon.Top + icon.Bottom) / 2.0));
        // Next to the taskbar, whichever side that is on.
        double Fit(double at, double low, double high) => Math.Max(low, Math.Min(high, at));
        var card = new Rect(
            new Point(
                Fit(from.X - size.Width / 2, work.Left + Gap, work.Right - size.Width - Gap),
                Fit(from.Y - size.Height / 2, work.Top + Gap, work.Bottom - size.Height - Gap)), size);
        // Reaches over the taskbar, so things can fly out of it.
        var frame = Rect.Inflate(card, Margin, Margin);
        frame.Union(Rect.Inflate(new Rect(from, from), 24, 24));
        var landing = new Landing((Point)(from - frame.TopLeft), new Rect((Point)(card.TopLeft - frame.TopLeft), size));

        (content, var open, close) = make(landing);
        var made = window = new Window
        {
            WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false,
            ShowActivated = false, Topmost = true, Title = "Brain Fried", Content = content, WindowStartupLocation = WindowStartupLocation.Manual,
            FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI"), UseLayoutRounding = true, IsHitTestVisible = onLeave != null,
        };
        var handle = new WindowInteropHelper(made).EnsureHandle();
        Native.AddStyle(handle, Native.ToolWindow | (onLeave == null ? Native.ClickThrough | Native.NoActivate : 0));
        var pixels = new Native.Rect
        {
            Left = (int)(frame.Left * scale), Top = (int)(frame.Top * scale), Right = (int)Math.Ceiling(frame.Right * scale), Bottom = (int)Math.Ceiling(frame.Bottom * scale),
        };
        // Twice, because the first one can change how big its pixels are.
        Native.Place(handle, pixels);
        Native.Place(handle, pixels);
        made.Show();
        Native.Place(handle, pixels);
        IsOpen = true;
        if (onLeave != null)
        {
            made.KeyDown += (_, key) => { if (key.Key == Key.Escape) onLeave(); };
            Native.SetForegroundWindow(handle);
            made.Activate();
            made.Deactivated += (_, _) => { if (window == made && IsOpen) onLeave(); };
        }
        // Only once the closed state is on screen, or there is nothing to spring from.
        made.Dispatcher.BeginInvoke(DispatcherPriority.ContextIdle, new Action(() => { if (window == made && IsOpen) open(); }));
    }

    public void Close(Action? then = null)
    {
        if (!IsOpen || window is not { } closing) return;
        IsOpen = false;
        close();
        Later.Do(0.3, () =>
        {
            closing.Close();
            if (window == closing) (window, content) = (null, null);
            then?.Invoke();
        });
    }
}

static class Later
{
    public static DispatcherTimer Do(double seconds, Action act)
    {
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(seconds) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            act();
        };
        timer.Start();
        return timer;
    }
}

/// A spring, in seconds rather than in how far along it is.
sealed class Spring : EasingFunctionBase
{
    readonly double speed, damping;
    public double Seconds { get; }

    /// `response` is about how long a swing takes, and `damping` below 1 lets it overshoot.
    public Spring(double response, double damping)
    {
        (speed, this.damping) = (2 * Math.PI / response, Math.Min(0.999, damping));
        Seconds = 6.2 / (speed * this.damping);
        EasingMode = EasingMode.EaseIn;
    }

    protected override double EaseInCore(double t)
    {
        if (t >= 1) return 1;
        var (at, swing) = (t * Seconds, speed * Math.Sqrt(1 - damping * damping));
        return 1 - Math.Exp(-damping * speed * at) * (Math.Cos(swing * at) + damping * speed / swing * Math.Sin(swing * at));
    }

    protected override Freezable CreateInstanceCore() => new Spring(2 * Math.PI / speed, damping);
}

static class Motion
{
    public static void Spring(this IAnimatable what, DependencyProperty property, double to, double response, double damping, double delay = 0)
    {
        var spring = new Spring(response, damping);
        what.BeginAnimation(property, new DoubleAnimation(to, TimeSpan.FromSeconds(spring.Seconds)) { EasingFunction = spring, BeginTime = TimeSpan.FromSeconds(delay) }, HandoffBehavior.SnapshotAndReplace);
    }

    public static void Glide(this IAnimatable what, DependencyProperty property, double to, double seconds, double delay = 0) =>
        what.BeginAnimation(property, new DoubleAnimation(to, TimeSpan.FromSeconds(seconds)) { EasingFunction = new CubicEase { EasingMode = EasingMode.EaseInOut }, BeginTime = TimeSpan.FromSeconds(delay) });
}
