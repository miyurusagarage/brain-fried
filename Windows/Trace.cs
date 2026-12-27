using System;
using System.Collections.Generic;
using System.Linq;

namespace BrainFried;

/// Where attention is: an app, a window in it, and the tab or agent in use there.
record struct Place(string App, long Window = 0, long Tab = 0, int Agent = 0)
{
    /// The same place, now known in more detail.
    public readonly bool Refines(Place other) =>
        App == other.App && (other.Window == 0
            || Window == other.Window && (other.Tab == 0 || other.Tab == Tab) && (other.Agent == 0 || other.Agent == Agent));

    public readonly object ToJson() => new Dictionary<string, object?> { ["app"] = App, ["window"] = Window, ["tab"] = Tab, ["agent"] = Agent };
    public static Place From(Json json) =>
        new(json["app"].String, (long)json["window"].Number, (long)json["tab"].Number, (int)json["agent"].Number);
}

/// How much the hands did. Amounts only: there is no way to tell which keys.
record struct Hands(int Keys = 0, int Clicks = 0, int Scrolls = 0)
{
    /// From 0 to 1. Typing counts for most, because it is making something.
    public readonly double Effort =>
        Math.Sqrt(Math.Min(1, Math.Max(Keys / 30.0, Math.Max(Math.Min(0.55, Clicks / 10.0), Math.Min(0.45, Scrolls / 300.0)))));

    /// Whether this could have been going to another chat: a click or a shortcut.
    public readonly bool CouldSwitch => Clicks > 0 || Keys is >= 1 and < 5;

    public static Hands operator +(Hands a, Hands b) => new(a.Keys + b.Keys, a.Clicks + b.Clicks, a.Scrolls + b.Scrolls);
}

/// The last ten minutes of attention, ten seconds at a time. The same as Trace.swift.
sealed class Trace
{
    public const double Length = 10;
    public const int Count = 60;
    const int Recent = 12;

    public sealed class Slice
    {
        public int Id;
        public List<Place> Places = new();
        public Hands Hands;
        public Place? Place => Places.Count > 0 ? Places[Places.Count - 1] : null;
    }

    public List<Slice> Slices { get; }

    public Trace(double now) => Slices = Enumerable.Range((int)(now / Length) - Count + 1, Count).Select(id => new Slice { Id = id }).ToList();

    /// `place` is empty while nobody is there.
    public void Add(Place? place, Hands hands, double now)
    {
        var id = (int)(now / Length);
        var last = Slices[Count - 1].Id;
        if (id > last)
        {
            for (var i = Math.Max(last + 1, id - Count + 1); i <= id; i++) Slices.Add(new Slice { Id = i });
            Slices.RemoveRange(0, Slices.Count - Count);
        }
        var end = Slices[Count - 1];
        end.Hands += hands;
        if (place is not { } next || next == end.Place) return;
        if (end.Place is { } before && next.Refines(before)) end.Places.RemoveAt(end.Places.Count - 1);
        end.Places.Add(next);
    }

    /// Apps and the seconds spent in each, longest first.
    public List<(string App, double Seconds)> Shares =>
        Slices.Where(s => s.Place != null).GroupBy(s => s.Place!.Value.App).Select(g => (g.Key, g.Count() * Length))
            .OrderByDescending(s => s.Item2).ThenBy(s => s.Key, StringComparer.Ordinal).ToList();

    /// What the last couple of minutes look like, and the number behind it.
    public (string Name, string Detail) Pattern(Pan pan, double now)
    {
        var jumps = pan.Jumps(now);
        var stay = Short(now - pan.Arrived);
        var jumped = $"{jumps} jump{(jumps == 1 ? "" : "s")} in 2 min";
        var last = Slices.Skip(Count - Recent).ToList();
        var typed = last.Count(s => s.Hands.Keys >= 5);
        var scrolled = last.Count(s => s.Hands.Scrolls >= 30);

        if (pan.Idle >= 60) return ("Hands off", Short(pan.Idle));
        if (pan.Agents >= 3) return ($"Talking to {pan.Agents} agents", jumps > 0 ? jumped : "in 10 min");
        var places = last.SelectMany(s => s.Places).Distinct().ToList();
        if (jumps >= 4)
        {
            var apps = places.Select(p => p.App).Distinct().OrderBy(a => a, StringComparer.Ordinal).ToList();
            if (pan.Places(now) == 2) return (apps.Count == 2 ? $"{apps[0]} ⇄ {apps[1]}" : "Back and forth", jumped);
            return (apps.Count == 1 && places.All(p => p.Tab != 0) ? "Tab hopping" : "All over the place", jumped);
        }
        if (jumps >= 2) return ("A bit restless", jumped);
        if (jumps == 0 && places.Count >= 5) return ("Just looking around", "free");
        if (typed >= 6) return ("In the zone", stay);
        if (scrolled >= 6 && typed <= 2) return ("Just scrolling", stay);
        return ("On one thing", stay);
    }

    public static string Short(double seconds) =>
        seconds < 60 ? "<1 min" : seconds < 3600 ? $"{(int)(seconds / 60)} min" : $"{(int)(seconds / 3600)} h";
}
