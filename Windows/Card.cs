using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace BrainFried;

/// What the card shows. `App` keeps it up to date.
sealed class Kitchen
{
    public Pan Pan = new(0);
    public int Burnt;
    public Trace Trace = new(0);
    public (string Name, string Detail) Pattern = ("", "");
    public Func<string, (ImageSource? Icon, Color Tint)> Look = _ => (null, Colors.White);
    public Link.State Share;
    /// Other computers that share the egg right now.
    public int Others;
    /// Something the egg just said, in place of its state.
    public string? Line;

    public static (string, string) Words(Stage stage) => stage switch
    {
        Stage.Fresh => ("Fresh", "One thing at a time."),
        Stage.Warm => ("Warm", "You’re starting to juggle."),
        Stage.Sizzling => ("Sizzling", "Pick one and stay there."),
        Stage.Crispy => ("Crispy", "Put something down. Now."),
        _ => ("Fried", "Hands off everything."),
    };
}

/// The expanded view: the egg leaps out from beside the clock and lands in its pan.
sealed class Card : Canvas
{
    public static readonly Size Size = new(300, 356);
    const double Wide = 272;

    readonly Kitchen kitchen;
    readonly Landing landing;
    readonly EggView egg = new();
    readonly Stove stove = new();
    readonly Splatter splatter = new();
    readonly Wave wave = new();
    readonly Border glass = Ui.Glass(28), bar = new() { Height = 6, CornerRadius = new CornerRadius(3), HorizontalAlignment = HorizontalAlignment.Left, Width = 6 };
    readonly TextBlock title = Ui.Text("", 19, FontWeights.Bold), hint = Ui.Text("", 12, FontWeights.Normal, 0.6);
    readonly TextBlock pattern = Ui.Text("", 13, FontWeights.SemiBold), detail = Ui.Text("", 12, FontWeights.Normal, 0.6), burnt = Ui.Text("", 12, FontWeights.SemiBold, 0.6);
    readonly StackPanel legend = new() { Orientation = Orientation.Horizontal, Height = 20 }, burns = new() { Orientation = Orientation.Horizontal, ToolTip = "Burnt today" };
    readonly Button share;
    readonly Grid card = new() { Width = Size.Width, Height = Size.Height, Opacity = 0 };
    readonly ScaleTransform grow = new(0.1, 0.1), shrink = new(Art.IconScale / Art.Scale, Art.IconScale / Art.Scale);
    readonly TranslateTransform fly = new(), sink = new(0, 46);
    readonly RotateTransform tilt = new(10);
    readonly DockPanel corners;
    readonly FrameworkElement words, heat, attention;
    readonly DispatcherTimer wobble = new(DispatcherPriority.Render);
    string legendShown = "";
    double wobbled = Senses.Now, opened;

    public Card(Kitchen kitchen, Landing landing, Action onPoke, Action onShare, Action onQuit)
    {
        (this.kitchen, this.landing) = (kitchen, landing);
        var at = landing.Card;

        // The card, back to front.
        card.Children.Add(glass);
        stove.VerticalAlignment = VerticalAlignment.Top;
        stove.Margin = new Thickness(0, 2, 0, 0);
        stove.RenderTransform = new TransformGroup { Children = { tilt, sink } };
        stove.RenderTransformOrigin = new Point(0.5, 0.5);
        card.Children.Add(stove);

        title.HorizontalAlignment = hint.HorizontalAlignment = HorizontalAlignment.Center;
        hint.Margin = new Thickness(0, 1, 0, 0);
        words = new StackPanel { Children = { title, hint }, Height = 44 };

        bar.Background = new LinearGradientBrush
        {
            // The colours span the whole bar, so its end shows how hot it is.
            MappingMode = BrushMappingMode.Absolute, EndPoint = new Point(Wide, 0),
            GradientStops = { new(Art.Rgb(0xffd60a), 0), new(Art.Rgb(0xff9f0a), 0.33), new(Art.Rgb(0xff453a), 0.67), new(Art.Rgb(0x8c140d), 1) },
        };
        heat = new Grid { Height = 6, Margin = new Thickness(0, 12, 0, 0), Children = { new Border { CornerRadius = new CornerRadius(3), Background = Art.Fill(0xffffff, 0.1) }, bar } };

        DockPanel.SetDock(detail, Dock.Right);
        detail.Margin = new Thickness(10, 1, 0, 0);
        wave.Margin = new Thickness(0, 11, 0, 11);
        attention = new Border
        {
            CornerRadius = new CornerRadius(17), Background = Art.Fill(0xffffff, 0.075), Padding = new Thickness(12), Margin = new Thickness(0, 14, 0, 0),
            Child = new StackPanel { Children = { new DockPanel { Children = { detail, pattern }, Height = 18 }, wave, legend } },
        };
        card.Children.Add(new StackPanel { Children = { words, heat, attention }, Width = Wide, Margin = new Thickness(0, 148, 0, 0), VerticalAlignment = VerticalAlignment.Top });

        var small = new Image { Source = Art.Icon(1, Stage.Fried, 0, 40), Width = 20, Height = 20, Margin = new Thickness(0, 0, 5, 0) };
        burnt.VerticalAlignment = VerticalAlignment.Center;
        burns.Children.Add(small);
        burns.Children.Add(burnt);
        share = Ui.Round("\uE977", "Share", onShare);
        var quit = Ui.Round("\uE7E8", "Quit", onQuit);
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Children = { share, quit } };
        DockPanel.SetDock(buttons, Dock.Right);
        corners = new DockPanel { Margin = new Thickness(12), VerticalAlignment = VerticalAlignment.Top, Children = { buttons, burns } };
        card.Children.Add(corners);
        foreach (var piece in new[] { words, heat, attention, corners }) piece.Opacity = 0;

        card.RenderTransform = grow;
        (grow.CenterX, grow.CenterY) = (Clamp(landing.Icon.X - at.X, Size.Width), Clamp(landing.Icon.Y - at.Y, Size.Height));
        Put(card, at.TopLeft);

        // The egg, on its own, because it leaves the card.
        var rest = new Point(at.X + (Size.Width - egg.Width) / 2, at.Y + 2);
        var middle = new Point(101 * Art.Scale, 97 * Art.Scale);
        (shrink.CenterX, shrink.CenterY) = (middle.X, middle.Y);
        (fly.X, fly.Y) = (landing.Icon.X - rest.X - middle.X, landing.Icon.Y - rest.Y - middle.Y);
        var flying = new Grid { Children = { egg }, RenderTransform = new TransformGroup { Children = { shrink, fly } }, Cursor = Cursors.Hand };
        flying.MouseLeftButtonDown += (_, _) => onPoke();
        System.Windows.Automation.AutomationProperties.SetName(egg, "Egg");
        Put(flying, rest);
        Put(splatter, new Point(rest.X + middle.X, rest.Y + middle.Y + 14));
        wobble.Tick += (_, _) => Wobble();
        Show();
    }

    static double Clamp(double value, double high) => Math.Max(0, Math.Min(high, value));

    void Put(UIElement what, Point at)
    {
        SetLeft(what, at.X);
        SetTop(what, at.Y);
        Children.Add(what);
    }

    public void Open()
    {
        opened = wobbled = Senses.Now;
        card.Spring(OpacityProperty, 1, 0.3, 0.999);
        foreach (var side in new[] { ScaleTransform.ScaleXProperty, ScaleTransform.ScaleYProperty })
        {
            grow.Spring(side, 1, 0.42, 0.76);
            shrink.Spring(side, 1, 0.46, 0.62);
        }
        foreach (var way in new[] { TranslateTransform.XProperty, TranslateTransform.YProperty }) fly.Spring(way, 0, 0.46, 0.62);
        sink.Spring(TranslateTransform.YProperty, 0, 0.4, 0.66, 0.05);
        tilt.Spring(RotateTransform.AngleProperty, 0, 0.4, 0.66, 0.05);
        foreach (var (piece, delay) in new[] { (words, 0.12), (heat, 0.16), (corners, 0.18), (attention, 0.2) }) Ui.Arrive(piece, true, delay);
        Heat();
        wave.Rise(opened);
        // Squash as it hits the pan.
        Later.Do(0.27, Jolt);
        wobble.Interval = TimeSpan.FromMilliseconds(16);
        wobble.Start();
    }

    public void Close()
    {
        wobble.Stop();
        var icon = Art.IconScale / Art.Scale;
        card.Glide(OpacityProperty, 0, 0.24);
        foreach (var side in new[] { ScaleTransform.ScaleXProperty, ScaleTransform.ScaleYProperty })
        {
            grow.Glide(side, 0.1, 0.24);
            shrink.Glide(side, icon, 0.26);
        }
        var (x, y) = ((double)fly.GetAnimationBaseValue(TranslateTransform.XProperty), (double)fly.GetAnimationBaseValue(TranslateTransform.YProperty));
        fly.Glide(TranslateTransform.XProperty, x, 0.26);
        fly.Glide(TranslateTransform.YProperty, y, 0.26);
        foreach (var piece in new[] { words, heat, attention, corners }) Ui.Arrive(piece, false, 0);
    }

    /// It hit the pan, or somebody poked it.
    public void Jolt()
    {
        egg.Squash();
        splatter.Go();
    }

    void Wobble()
    {
        var now = Senses.Now;
        // Quick while the bars rise, then slow enough to be cheap.
        wobble.Interval = TimeSpan.FromMilliseconds(now - opened < 1.4 ? 16 : 55);
        var seconds = now - wobbled;
        wobbled = now;
        egg.Wobble(now);
        stove.Wobble(now, seconds);
        wave.Wobble(now, seconds);
    }

    void Heat() => bar.Spring(WidthProperty, Math.Max(6, Wide * kitchen.Pan.Heat / 100), 0.55, 0.85);

    public void Show()
    {
        var pan = kitchen.Pan;
        egg.Show(pan.Heat, pan.Stage);
        stove.Show(pan.InPlay, pan.Stage);
        glass.Background = Ui.Glow(pan.Heat / 100);
        bar.Effect = pan.Heat < 5 ? null : new DropShadowEffect { Color = Colors.Orange, BlurRadius = 12, ShadowDepth = 0, Opacity = pan.Heat / 100 * 0.8 };
        if (opened > 0) Heat();
        var (name, advice) = kitchen.Line is { } line ? (line, " ") : Kitchen.Words(pan.Stage);
        Say(title, name);
        Say(hint, advice);
        Say(pattern, kitchen.Pattern.Name);
        detail.Text = kitchen.Pattern.Detail;
        wave.Show(kitchen.Trace, app => kitchen.Look(app).Tint);
        ShowLegend();
        burns.Visibility = kitchen.Burnt > 0 ? Visibility.Visible : Visibility.Hidden;
        burnt.Text = kitchen.Burnt.ToString();
        share.Visibility = kitchen.Share == Link.State.None ? Visibility.Collapsed : Visibility.Visible;
        ((TextBlock)share.Content).Text = kitchen.Share == Link.State.Lost ? "\uF384" : "\uE977";
        share.Foreground = kitchen.Share == Link.State.On && kitchen.Others > 0 ? Ui.Lit : Ui.Quiet;
        share.ToolTip = kitchen.Share switch
        {
            Link.State.Lost => "Can’t reach your other computers",
            Link.State.On => kitchen.Others > 0 ? $"Shared with {kitchen.Others} other computer{(kitchen.Others == 1 ? "" : "s")}" : "No other computer is on",
            _ => "Share this egg with your other computers",
        };
    }

    /// New words slide in.
    static void Say(TextBlock where, string words)
    {
        if (where.Text == words) return;
        var isFirst = where.Text == "";
        where.Text = words;
        if (isFirst) return;
        var slide = new TranslateTransform(0, 7);
        where.RenderTransform = slide;
        slide.Spring(TranslateTransform.YProperty, 0, 0.34, 0.8);
        where.BeginAnimation(OpacityProperty, new System.Windows.Media.Animation.DoubleAnimation(0, 1, TimeSpan.FromSeconds(0.2)));
    }

    void ShowLegend()
    {
        var shares = kitchen.Trace.Shares.Take(4).Select(s => (s.App, Time: s.Seconds < 60 ? "<1m" : $"{(int)(s.Seconds / 60)}m")).ToList();
        var next = string.Join("\n", shares);
        if (next == legendShown) return;
        legendShown = next;
        legend.Children.Clear();
        foreach (var (app, time) in shares)
        {
            var text = Ui.Text(time, 11, FontWeights.Medium, 0.6);
            (text.VerticalAlignment, text.Margin) = (VerticalAlignment.Center, new Thickness(5, 0, 11, 0));
            var icon = new Image { Source = kitchen.Look(app).Icon, Width = 20, Height = 20 };
            RenderOptions.SetBitmapScalingMode(icon, BitmapScalingMode.HighQuality);
            legend.Children.Add(new StackPanel { Orientation = Orientation.Horizontal, ToolTip = app, Children = { icon, text } });
        }
    }
}

/// What the egg says when the card is closed.
static class Speech
{
    const double Height = 34;

    public static Size SizeOf(string line)
    {
        var text = Text(line);
        text.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        return new Size(Math.Ceiling(text.DesiredSize.Width) + 32, Height);
    }

    static TextBlock Text(string line)
    {
        var text = Ui.Text(line, 13, FontWeights.SemiBold);
        text.FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI");
        (text.HorizontalAlignment, text.VerticalAlignment) = (HorizontalAlignment.Center, VerticalAlignment.Center);
        return text;
    }

    public static (UIElement, Action, Action) Make(string line, Landing landing)
    {
        var bubble = Ui.Glass(17);
        (bubble.Width, bubble.Height, bubble.Child, bubble.Opacity) = (landing.Card.Width, landing.Card.Height, Text(line), 0);
        var grow = new ScaleTransform(0.2, 0.2, Math.Max(0, Math.Min(bubble.Width, landing.Icon.X - landing.Card.X)), landing.Icon.Y > landing.Card.Y ? bubble.Height : 0);
        bubble.RenderTransform = grow;
        var canvas = new Canvas { Children = { bubble } };
        Canvas.SetLeft(bubble, landing.Card.X);
        Canvas.SetTop(bubble, landing.Card.Y);
        void To(double size, double opacity, bool isOpen)
        {
            foreach (var side in new[] { ScaleTransform.ScaleXProperty, ScaleTransform.ScaleYProperty })
                if (isOpen) grow.Spring(side, size, 0.36, 0.62);
                else grow.Glide(side, size, 0.2);
            bubble.Glide(UIElement.OpacityProperty, opacity, isOpen ? 0.12 : 0.2);
        }
        return (canvas, () => To(1, 1, true), () => To(0.2, 0, false));
    }
}

/// Asks before anything leaves this computer.
static class Ask
{
    public static bool ToShare(string host)
    {
        var yes = false;
        var window = new Window
        {
            WindowStyle = WindowStyle.None, AllowsTransparency = true, Background = Brushes.Transparent, SizeToContent = SizeToContent.WidthAndHeight, ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterScreen, Topmost = true, Title = "Brain Fried", FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI"), UseLayoutRounding = true,
        };
        var egg = new EggView { Margin = new Thickness(0, 0, 0, 0) };
        egg.Show(10, Stage.Fresh);
        var pan = new Stove();
        pan.Wobble(0, 0);
        var title = Ui.Text("Share one egg?", 19, FontWeights.Bold);
        var text = Ui.Text($"All your computers heat the same egg, through {host}. It hears when you type and switch. Never what or where.", 13, FontWeights.Normal, 0.7);
        (title.HorizontalAlignment, text.TextWrapping, text.TextAlignment, text.Margin) = (HorizontalAlignment.Center, TextWrapping.Wrap, TextAlignment.Center, new Thickness(0, 6, 0, 18));
        var share = Ui.Button(Bold("Share"), "Share", 17, Color.FromRgb(255, 201, 51), Color.FromRgb(255, 219, 102), () => { yes = true; window.Close(); });
        var no = Ui.Button(Ui.Text("Not now", 13, FontWeights.Medium, 0.8), "Not now", 17, Color.FromArgb(18, 255, 255, 255), Color.FromArgb(46, 255, 255, 255), window.Close);
        (share.Height, share.IsDefault, no.Height, no.IsCancel, no.Margin) = (34, true, 34, true, new Thickness(0, 8, 0, 0));
        var glass = Ui.Glass(28);
        (glass.Margin, glass.Padding, glass.Width) = (new Thickness(44), new Thickness(24, 6, 24, 22), 320);
        glass.Child = new StackPanel { Children = { new Grid { Children = { pan, egg } }, title, text, share, no } };
        glass.MouseLeftButtonDown += (_, _) => window.DragMove();
        window.Content = glass;
        window.Loaded += (_, _) => { Native.SetForegroundWindow(new System.Windows.Interop.WindowInteropHelper(window).Handle); window.Activate(); };
        window.ShowDialog();
        return yes;
    }

    static TextBlock Bold(string text)
    {
        var bold = Ui.Text(text, 14, FontWeights.Bold);
        bold.Foreground = Art.Fill(0x000000, 0.85);
        return bold;
    }
}
