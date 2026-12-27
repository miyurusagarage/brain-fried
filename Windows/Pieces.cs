using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Data;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;

namespace BrainFried;

/// The egg on its own, always slightly alive.
sealed class EggView : FrameworkElement
{
    static readonly Point Middle = new(Art.Size.Width * 0.45, Art.Size.Height * 0.72);
    readonly ScaleTransform breath = new(1, 1, Middle.X, Art.Size.Height * 0.64), squash = new(1, 1, Middle.X, Middle.Y);
    readonly TranslateTransform shiver = new();
    Drawing white = Art.White(0), yolk = Art.Yolk(0, Stage.Fresh);
    (double, Stage) shown = (0, Stage.Fresh);

    public EggView()
    {
        (Width, Height) = (Art.Size.Width, Art.Size.Height);
        RenderTransform = squash;
    }

    public void Show(double heat, Stage stage)
    {
        var next = (Math.Round(heat / 2) / 50, stage);
        if (next == shown) return;
        shown = next;
        (white, yolk) = (Art.White(next.Item1), Art.Yolk(next.Item1, stage));
        InvalidateVisual();
    }

    public void Wobble(double t)
    {
        var shake = shown.Item2 == Stage.Crispy ? 1.3 : shown.Item2 == Stage.Sizzling ? 0.6 : 0;
        breath.ScaleY = 1 + Math.Sin(t * 2.4) * 0.022;
        (shiver.X, shiver.Y) = (Math.Sin(t * 47) * shake, Math.Cos(t * 39) * shake * 0.5);
    }

    /// Flat for a moment, then back.
    public void Squash()
    {
        foreach (var (property, flat) in new[] { (ScaleTransform.ScaleXProperty, 1.26), (ScaleTransform.ScaleYProperty, 0.74) })
        {
            var spring = new Spring(0.3, 0.42);
            var back = new EasingDoubleKeyFrame(1, TimeSpan.FromSeconds(0.09 + spring.Seconds), spring);
            squash.BeginAnimation(property, new DoubleAnimationUsingKeyFrames { KeyFrames = { new EasingDoubleKeyFrame(flat, TimeSpan.FromSeconds(0.09)), back } });
        }
    }

    protected override void OnRender(DrawingContext to)
    {
        to.PushTransform(new ScaleTransform(Art.Scale, Art.Scale));
        to.DrawDrawing(white);
        to.Pop();
        to.PushTransform(shiver);
        to.PushTransform(breath);
        to.PushTransform(new ScaleTransform(Art.Scale, Art.Scale));
        to.DrawDrawing(yolk);
    }

    /// Only the egg can be poked, not the air around it.
    protected override HitTestResult? HitTestCore(PointHitTestParameters hit)
    {
        var (x, y) = ((hit.HitPoint.X / Art.Scale - 103) / 63, (hit.HitPoint.Y / Art.Scale - 97) / 33);
        return x * x + y * y <= 1 ? new PointHitTestResult(this, hit.HitPoint) : null;
    }
}

/// The pan, a flame for each thing being worked on, and steam when it is hot.
sealed class Stove : FrameworkElement
{
    readonly double[] flames = new double[6];
    double steam, t;
    int jobs;
    Stage stage;

    static readonly Brush Outer = Fade(Color.FromRgb(255, 92, 26), Color.FromRgb(255, 158, 36)), Inner = Art.Fill(0xffe380);
    static readonly Brush Puff = new RadialGradientBrush(new GradientStopCollection
    {
        // Gentle at both ends, or it looks like a ball.
        new(Color.FromArgb(255, 255, 255, 255), 0), new(Color.FromArgb(150, 255, 255, 255), 0.35), new(Color.FromArgb(38, 255, 255, 255), 0.7), new(Color.FromArgb(0, 255, 255, 255), 1),
    });

    static Brush Fade(Color top, Color bottom)
    {
        var brush = new LinearGradientBrush(top, bottom, 90);
        brush.Freeze();
        return brush;
    }

    public Stove() => (Width, Height, IsHitTestVisible) = (Art.Size.Width, Art.Size.Height, false);

    public void Show(int jobs, Stage stage) => (this.jobs, this.stage) = (jobs, stage);

    public void Wobble(double t, double seconds)
    {
        this.t = t;
        for (var i = 0; i < flames.Length; i++) flames[i] += ((i < jobs ? 1 : 0) - flames[i]) * Math.Min(1, seconds * 8);
        steam += ((stage >= Stage.Sizzling ? 1 : 0) - steam) * Math.Min(1, seconds * 4);
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext to)
    {
        const double height = 27, wide = height * 0.79;
        var total = flames.Sum() * wide;
        var x = Width / 2 - 10 * Art.Scale - total / 2;
        for (var i = 0; i < flames.Length; i++)
        {
            if (flames[i] < 0.02) continue;
            var beat = t * 9 + i * 2.1;
            to.PushTransform(new TranslateTransform(x + flames[i] * wide / 2, 172 * Art.Scale));
            to.PushTransform(new RotateTransform(Math.Sin(beat * 0.7) * 3));
            var size = flames[i] * height / 30;
            to.PushTransform(new ScaleTransform(size * (1 - Math.Sin(beat * 1.3) * 0.05), size * (0.9 + Math.Sin(beat) * 0.07 + Math.Sin(beat * 2.3) * 0.05)));
            to.DrawGeometry(Outer, null, Art.Flame);
            to.PushTransform(new ScaleTransform(0.5, 0.5));
            to.DrawGeometry(Inner, null, Art.Flame);
            for (var pop = 0; pop < 4; pop++) to.Pop();
            x += flames[i] * wide;
        }
        to.PushTransform(new ScaleTransform(Art.Scale, Art.Scale));
        to.DrawDrawing(Art.Pan);
        to.Pop();
        if (steam < 0.02) return;
        var thick = stage >= Stage.Crispy;
        for (var i = 0; i < (thick ? 14 : 8); i++)
        {
            var life = (t / 2.6 + i * 0.377) % 1;
            // Soft at the edges, so bigger than it looks.
            var r = (4 + life * 11) * 1.9;
            to.PushOpacity(steam * Math.Sin(life * Math.PI) * (thick ? 0.3 : 0.2));
            to.DrawEllipse(Puff, null, new Point(Width * 0.45 + Math.Sin(i * 2.4) * 44 + Math.Sin(t * 1.4 + i) * 6 * life, Height * (0.62 - life * 0.6)), r, r);
            to.Pop();
        }
    }
}

/// Oil that jumps when the egg lands or is poked.
sealed class Splatter : FrameworkElement
{
    public static readonly DependencyProperty LifeProperty =
        DependencyProperty.Register("Life", typeof(double), typeof(Splatter), new FrameworkPropertyMetadata(1.0, FrameworkPropertyMetadataOptions.AffectsRender));

    static readonly Brush Oil = Art.Fill(0xffcc59);

    public Splatter() => IsHitTestVisible = false;
    public void Go() => BeginAnimation(LifeProperty, new DoubleAnimation(0, 1, TimeSpan.FromSeconds(0.5)));

    protected override void OnRender(DrawingContext to)
    {
        var life = (double)GetValue(LifeProperty);
        if (life >= 1) return;
        to.PushOpacity(1 - life * life);
        for (var i = 0; i < 9; i++)
        {
            var (angle, reach) = (Math.PI * (1.06 + i / 8.0 * 0.88), 58 + i * 37 % 23);
            var r = (3 + i % 3) / 2.0;
            to.DrawEllipse(Oil, null, new Point(Math.Cos(angle) * reach * (0.5 + life * 0.6), Math.Sin(angle) * reach * 0.5 * Math.Sin(life * Math.PI * 0.95) * 1.5), r, r);
        }
    }
}

/// The last ten minutes. Tall bars are busy hands, colours are where they were: one long block
/// is focus, confetti is not.
sealed class Wave : FrameworkElement
{
    static readonly Brush Nobody = new SolidColorBrush(Color.FromArgb(33, 255, 255, 255));
    readonly double[] heights = new double[Trace.Count];
    List<Trace.Slice> slices = new();
    Dictionary<Place, Brush> tints = new();
    double opened = double.PositiveInfinity;
    int last;

    public Wave() => Height = 36;

    /// Each app has a colour, and each window, tab or agent in it a lighter shade.
    public void Show(Trace trace, Func<string, Color> tintOf)
    {
        slices = trace.Slices;
        var shades = new Dictionary<string, int>();
        tints = new();
        foreach (var place in slices.SelectMany(s => s.Places))
        {
            if (tints.ContainsKey(place)) continue;
            shades.TryGetValue(place.App, out var shade);
            shades[place.App] = shade + 1;
            tints[place] = new SolidColorBrush(Art.Mix(tintOf(place.App), Colors.White, new[] { 0, 0.4, 0.68 }[shade % 3]));
        }
    }

    public void Rise(double now) => opened = now;

    public void Wobble(double now, double seconds)
    {
        if (slices.Count == 0) return;
        // Bars move along with their time.
        var moved = last == 0 ? 0 : Math.Min(heights.Length, slices[0].Id - last);
        last = slices[0].Id;
        for (var i = 0; i < heights.Length; i++)
        {
            if (i + moved < heights.Length) heights[i] = heights[i + moved];
            else if (moved > 0) heights[i] = 0;
            var tall = now - opened < 0.2 + i * 0.006 ? 0 : slices[i].Place == null ? 2.7 : 4 + 32 * slices[i].Hands.Effort;
            heights[i] += (tall - heights[i]) * Math.Min(1, seconds * 11);
        }
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext to)
    {
        const double gap = 1.4;
        var wide = (ActualWidth - gap * (heights.Length - 1)) / heights.Length;
        for (var i = 0; i < slices.Count; i++)
        {
            var tall = heights[i];
            if (tall < 0.3) continue;
            var brush = slices[i].Place is { } place && tints.TryGetValue(place, out var tint) ? tint : Nobody;
            to.DrawRoundedRectangle(brush, null, new Rect(i * (wide + gap), (ActualHeight - tall) / 2, wide, tall), wide / 2, wide / 2);
        }
    }
}

static class Ui
{
    /// Dark glass, lit from the pan as it heats up.
    public static Border Glass(double corner, double heat = 0) => new()
    {
        CornerRadius = new CornerRadius(corner), BorderThickness = new Thickness(1), Background = Glow(heat),
        BorderBrush = new LinearGradientBrush(Color.FromArgb(61, 255, 255, 255), Color.FromArgb(18, 255, 255, 255), 90),
        Effect = new DropShadowEffect { BlurRadius = 36, ShadowDepth = 8, Direction = 270, Opacity = 0.45 },
    };

    public static Brush Glow(double heat) => new RadialGradientBrush
    {
        MappingMode = BrushMappingMode.Absolute, Center = new Point(150, 107), GradientOrigin = new Point(150, 107), RadiusX = 190, RadiusY = 190,
        GradientStops =
        {
            new GradientStop(Art.Mix(Art.Rgb(0x161312), Color.FromRgb(255, (byte)(255 * (0.62 - heat * 0.4)), 31), 0.2 + heat * 0.35), 0),
            new GradientStop(Art.Rgb(0x161312), 1),
        },
    };

    public static TextBlock Text(string text, double size, FontWeight weight, double opacity = 1) => new()
    {
        Text = text, FontSize = size, FontWeight = weight, Foreground = new SolidColorBrush(Color.FromArgb((byte)(255 * opacity), 255, 255, 255)),
        TextTrimming = TextTrimming.CharacterEllipsis,
    };

    /// A symbol from the font that Windows draws its own buttons with.
    public static TextBlock Symbol(string symbol) => new() { Text = symbol, FontSize = 13, FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"), VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };

    public static Button Button(object content, string name, double corner, Color rest, Color over, Action press)
    {
        var face = new FrameworkElementFactory(typeof(Border), "face");
        face.SetValue(Border.CornerRadiusProperty, new CornerRadius(corner));
        face.SetValue(Border.BackgroundProperty, new SolidColorBrush(rest));
        var inside = new FrameworkElementFactory(typeof(ContentPresenter));
        inside.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        inside.SetValue(FrameworkElement.VerticalAlignmentProperty, VerticalAlignment.Center);
        inside.SetValue(FrameworkElement.MarginProperty, new Thickness(7, 0, 7, 0));
        face.AppendChild(inside);
        var template = new ControlTemplate(typeof(Button)) { VisualTree = face };
        foreach (var (property, brush) in new[] { (UIElement.IsMouseOverProperty, over), (UIElement.IsKeyboardFocusedProperty, over) })
            template.Triggers.Add(new Trigger { Property = property, Value = true, Setters = { new Setter(Border.BackgroundProperty, new SolidColorBrush(brush), "face") } });
        template.Triggers.Add(new Trigger { Property = ButtonBase.IsPressedProperty, Value = true, Setters = { new Setter(UIElement.OpacityProperty, 0.7, "face") } });
        var button = new Button { Template = template, Content = content, FocusVisualStyle = null };
        button.Click += (_, _) => press();
        AutomationProperties.SetName(button, name);
        return button;
    }

    public static Button Round(string symbol, string help, Action press)
    {
        var button = Button(Symbol(symbol), help, 14, Color.FromArgb(18, 255, 255, 255), Color.FromArgb(46, 255, 255, 255), press);
        (button.Width, button.Height, button.ToolTip, button.Margin) = (28, 28, help, new Thickness(8, 0, 0, 0));
        button.Foreground = Quiet;
        ((TextBlock)button.Content).SetBinding(TextBlock.ForegroundProperty, new Binding("Foreground") { Source = button });
        return button;
    }

    public static readonly Brush Quiet = Art.Fill(0xffffff, 0.6), Lit = Art.Fill(0xffd60a);

    /// Rises into place a beat after the card opens, and leaves with it.
    public static void Arrive(UIElement what, bool isOpen, double delay)
    {
        if (what.RenderTransform is not TranslateTransform rise || rise.IsFrozen) what.RenderTransform = rise = new TranslateTransform(0, 16);
        if (isOpen)
        {
            what.Spring(UIElement.OpacityProperty, 1, 0.42, 0.999, delay);
            rise.Spring(TranslateTransform.YProperty, 0, 0.42, 0.78, delay);
        }
        else what.Glide(UIElement.OpacityProperty, 0, 0.14);
    }
}
