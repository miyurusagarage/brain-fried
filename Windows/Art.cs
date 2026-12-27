using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace BrainFried;

/// The drawings, on a 220 × 176 canvas shown smaller. The same shapes as Art.swift.
static class Art
{
    public const double Scale = 0.82;
    public static readonly Size Size = new(220 * Scale, 176 * Scale);
    /// How big the egg is in its slot by the clock, next to the one in the card.
    public const double IconScale = 0.22;

    static readonly Geometry WhiteShape = Shape("M44 106C38 94 52 86 66 88C76 78 98 80 108 84C124 78 146 84 150 94C166 98 162 112 148 114C142 124 120 122 110 125C92 131 78 124 70 121C54 124 44 116 44 106Z");
    static readonly Geometry YolkShape = Shape("M70 100C70 78 82 68 99 68C116 68 128 78 128 100C128 109 114 113 99 113C84 113 70 109 70 100Z");
    public static readonly Geometry Flame = Shape("M0 0C-11 0 -12 -11 -6 -18C-5 -13 -2 -13 -2 -17C-2 -24 1 -27 3 -30C4 -22 11 -18 10 -9C10 -3 6 0 0 0Z");

    static readonly int[] Whites = { 0xfffdf6, 0xfff9e8, 0xfae8c4, 0xba8a54, 0x2c201a };
    static readonly int[] Edges = { 0xf0eadc, 0xecd6aa, 0xc48a46, 0x6e4222, 0x16100e };
    static readonly int[] Yolks = { 0xffc41c, 0xffb40a, 0xf8960a, 0xce6210, 0x34241c };

    public static readonly Drawing Pan = Draw(to =>
    {
        to.DrawGeometry(Fill(0x4a4a54), null, Shape("M172 96L212 84Q219 83 219 89Q219 94 213 96L176 110Z"));
        to.DrawGeometry(Fill(0x303037), null, Shape("M18 104C22 132 48 146 100 146C152 146 178 132 182 104Z"));
        to.DrawEllipse(Fill(0x53535d), null, new Point(100, 104), 83, 33);
        to.DrawEllipse(Fill(0x1c1c20), null, new Point(100, 106), 75, 27);
        to.DrawGeometry(null, Line(Fill(0x77777f), 2), Shape("M34 98C46 84 78 78 104 79"));
    });

    public static Drawing White(double t) => Draw(to => DrawWhite(to, t, 2 + t * 5));
    public static Drawing Yolk(double t, Stage stage) => Draw(to => DrawYolk(to, t, stage, 2.6));

    static void DrawWhite(DrawingContext to, double t, double line) =>
        to.DrawGeometry(new SolidColorBrush(Blend(Whites, t)), Line(new SolidColorBrush(Blend(Edges, t)), line), WhiteShape);

    static void DrawYolk(DrawingContext to, double t, Stage stage, double line)
    {
        to.DrawGeometry(new SolidColorBrush(Blend(Yolks, t)), null, YolkShape);
        to.DrawGeometry(null, Line(new SolidColorBrush(Colors.White) { Opacity = 0.75 * (1 - t) }, 4), Shape("M79 85C82 78 87 75 93 74"));
        var ink = Fill(stage == Stage.Fried ? 0xe9ddd0 : 0x43260a);
        var pen = Line(ink, line);
        void Eyes(double r, double pupil)
        {
            foreach (var x in new[] { 86, 112 })
            {
                to.DrawEllipse(Brushes.White, Line(ink, 1.6), new Point(x, 90), r, r);
                to.DrawEllipse(ink, null, new Point(x, 90), pupil, pupil);
            }
            to.DrawGeometry(Fill(0x8fd3ff), null, Shape("M123 76q5 7 0 9q-5-2 0-9Z"));
        }
        switch (stage)
        {
            case Stage.Fresh: to.DrawGeometry(null, pen, Shape("M83 92q4-4 8 0M107 92q4-4 8 0M94 98q5 5 10 0")); break;
            case Stage.Warm:
                foreach (var x in new[] { 87, 111 }) to.DrawEllipse(ink, null, new Point(x, 91), 2.8 * line / 2.6, 2.8 * line / 2.6);
                to.DrawGeometry(null, pen, Shape("M94 100h10"));
                break;
            case Stage.Sizzling:
                Eyes(5.6, 2.5);
                to.DrawEllipse(ink, pen, new Point(99, 102), 2.4, 2);
                break;
            case Stage.Crispy:
                Eyes(7.5, 1.9);
                to.DrawGeometry(ink, pen, Shape("M92 101q7-5 14 0q1 8-7 8t-7-8Z"));
                break;
            default: to.DrawGeometry(null, pen, Shape("M82 86l9 9m0-9l-9 9M107 86l9 9m0-9l-9 9M91 104q4-4 8 0t8 0")); break;
        }
    }

    /// Just the egg, for the square by the clock. Rounder and with a bigger face, so it still
    /// reads at 16 pixels, and outlined to stay clear of light and dark taskbars.
    public static BitmapSource Icon(double t, Stage stage, int lean, int pixels) => Picture(pixels, to =>
    {
        to.PushTransform(new RotateTransform(lean * 7, 60, 70));
        to.PushTransform(new MatrixTransform(0.9, 0, 0, 1.75, 60 - 102 * 0.9, 63 - 105 * 1.75));
        to.DrawGeometry(null, Line(new SolidColorBrush(t > 0.7 ? Colors.White : Colors.Black) { Opacity = t > 0.7 ? 0.6 : 0.35 }, 10), WhiteShape);
        DrawWhite(to, t, 3 + t * 3);
        to.Pop();
        to.PushTransform(new MatrixTransform(1.34, 0, 0, 1.34, 60 - 99 * 1.34, 59 - 91 * 1.34));
        DrawYolk(to, t, stage, 4);
        to.Pop();
        to.Pop();
    });

    /// What is left by the clock while the egg is out.
    public static BitmapSource EmptyIcon(int pixels) => Picture(pixels, to =>
    {
        to.PushTransform(new MatrixTransform(0.53, 0, 0, 0.62, 2, -4));
        to.DrawGeometry(null, Line(new SolidColorBrush(Colors.White) { Opacity = 0.6 }, 10), Shape("M18 104C22 132 48 146 100 146C152 146 178 132 182 104C178 60 22 60 18 104Z"));
        to.DrawDrawing(Pan);
        to.Pop();
    });

    static BitmapSource Picture(int pixels, Action<DrawingContext> draw)
    {
        var visual = new DrawingVisual();
        using (var to = visual.RenderOpen())
        {
            to.PushTransform(new ScaleTransform(pixels / 120.0, pixels / 120.0));
            draw(to);
        }
        var picture = new RenderTargetBitmap(pixels, pixels, 96, 96, PixelFormats.Pbgra32);
        picture.Render(visual);
        picture.Freeze();
        return picture;
    }

    public static IntPtr Handle(BitmapSource picture)
    {
        var png = new PngBitmapEncoder { Frames = { BitmapFrame.Create(picture) } };
        using var bytes = new MemoryStream();
        png.Save(bytes);
        return Native.CreateIconFromResourceEx(bytes.ToArray(), (int)bytes.Length, true, 0x30000, picture.PixelWidth, picture.PixelHeight, 0);
    }

    /// How an app is drawn: its icon, and the colour of its bars.
    public static (ImageSource? Icon, Color Tint) Look(string path)
    {
        var info = new Native.FileInfo();
        Native.SHGetFileInfo(path, 0, ref info, Marshal.SizeOf<Native.FileInfo>(), 0x100);
        if (info.Icon == IntPtr.Zero) return (null, Colors.White);
        try
        {
            var icon = Imaging.CreateBitmapSourceFromHIcon(info.Icon, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions());
            icon.Freeze();
            return (icon, Tint(icon));
        }
        finally { Native.DestroyIcon(info.Icon); }
    }

    /// The colour an app icon reads as, bright enough for a dark card.
    static Color Tint(BitmapSource icon)
    {
        var small = new FormatConvertedBitmap(new TransformedBitmap(icon, new ScaleTransform(16.0 / icon.PixelWidth, 16.0 / icon.PixelHeight)), PixelFormats.Pbgra32, null, 0);
        var pixels = new byte[small.PixelWidth * small.PixelHeight * 4];
        small.CopyPixels(pixels, small.PixelWidth * 4, 0);
        var (red, green, blue, total) = (0.0, 0.0, 0.0, 0.0);
        for (var i = 0; i < pixels.Length; i += 4)
        {
            var (b, g, r) = (pixels[i] / 255.0, pixels[i + 1] / 255.0, pixels[i + 2] / 255.0);
            // Vivid pixels decide, so a logo beats its background.
            var weight = Math.Pow(Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b)), 2) + 0.001;
            (red, green, blue, total) = (red + r * weight, green + g * weight, blue + b * weight, total + weight);
        }
        (red, green, blue) = (red / total, green / total, blue / total);
        var (top, low) = (Math.Max(red, Math.Max(green, blue)), Math.Min(red, Math.Min(green, blue)));
        // Black and white icons have no colour to find.
        if (top == 0 || (top - low) / top < 0.12) return Color.FromRgb(199, 199, 199);
        // Brighter, and never more than three quarters colour.
        var keep = Math.Min(1, 0.75 / ((top - low) / top));
        byte Lift(double part) => (byte)(255 * 0.95 * (1 - (1 - part / top) * keep));
        return Color.FromRgb(Lift(red), Lift(green), Lift(blue));
    }

    /// Blends evenly spaced colours; `t` runs from 0 to 1.
    static Color Blend(int[] colors, double t)
    {
        var at = Math.Min(0.9999, Math.Max(0, t)) * (colors.Length - 1);
        return Mix(Rgb(colors[(int)at]), Rgb(colors[(int)at + 1]), at % 1);
    }

    public static Color Mix(Color a, Color b, double part)
    {
        byte Between(byte from, byte to) => (byte)(from + (to - from) * part);
        return Color.FromRgb(Between(a.R, b.R), Between(a.G, b.G), Between(a.B, b.B));
    }

    public static Color Rgb(int hex) => Color.FromRgb((byte)(hex >> 16), (byte)(hex >> 8), (byte)hex);
    public static SolidColorBrush Fill(int hex, double opacity = 1)
    {
        var brush = new SolidColorBrush(Rgb(hex)) { Opacity = opacity };
        brush.Freeze();
        return brush;
    }

    static Pen Line(Brush brush, double width) => new(brush, width) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round };

    static Geometry Shape(string path)
    {
        var shape = Geometry.Parse(path);
        shape.Freeze();
        return shape;
    }

    static Drawing Draw(Action<DrawingContext> draw)
    {
        var drawing = new DrawingGroup();
        using (var to = drawing.Open()) draw(to);
        drawing.Freeze();
        return drawing;
    }
}
