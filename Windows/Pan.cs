using System;
using System.Collections.Generic;
using System.Linq;

namespace BrainFried;

enum Stage { Fresh, Warm, Sizzling, Crispy, Fried }

/// How the egg cooks. The same rules as Pan.swift, line by line: change both, or neither.
/// Tests/rules.json is a recording of the Mac's egg that this one has to repeat exactly.
sealed class Pan
{
    public const double HandsOff = 30;
    const double Recent = 120, Memory = 420, HopMemory = 600, Focus = 120, Away = 45;
    const int Working = 4;
    static readonly double[] HopHeat = { 0, 0, 9, 17, 23 };

    public double Heat { get; private set; }
    public bool Fried { get; private set; }
    public Place? Place { get; private set; }
    public Place? Desk { get; private set; }
    public double Arrived { get; private set; }
    public double Lasted { get; private set; }
    public double Idle { get; private set; }
    public double Caught { get; private set; } = double.NegativeInfinity;
    public double Now { get; private set; }
    int keys;
    Dictionary<Place, double> worked = new();
    Dictionary<int, double> talked = new();
    Dictionary<long, int> threads = new();
    Dictionary<long, long> tabs = new();
    List<double> hopTimes = new();

    public Pan(double now, double heat = 0) => (Now, Arrived, Heat) = (now, now, heat);

    public int Hops => hopTimes.Count;
    public int InPlay => worked.Count;
    public int Places(double now) => worked.Count(w => now - w.Value < Recent);
    public int Agents => talked.Count;
    public int Jumps(double now) => hopTimes.Count(t => now - t < Recent);

    public Stage Stage => Fried ? Stage.Fried : Heat >= 75 ? Stage.Crispy : Heat >= 50 ? Stage.Sizzling : Heat >= 25 ? Stage.Warm : Stage.Fresh;
    /// How thick the smoke on the screen is, from 0 to 1.
    public double Haze => Fried ? 1 : Math.Max(0, (Heat - 75) / 25) * 0.4;
    public bool IsCalm => !Fried && Heat == 0;

    public void Look(Place next, int typed, double now)
    {
        if (next.Window == 0) next.Tab = 0;
        else
        {
            if (next.Agent == 0) next.Agent = threads.TryGetValue(next.Window, out var agent) ? agent : 0;
            else threads[next.Window] = next.Agent;
            if (next.Tab == 0) next.Tab = tabs.TryGetValue(next.Window, out var tab) ? tab : 0;
            else tabs[next.Window] = next.Tab;
            if (threads.Count + tabs.Count > 100)
            {
                var open = new HashSet<long>(worked.Keys.Select(p => p.Window)) { next.Window };
                threads = threads.Where(t => open.Contains(t.Key)).ToDictionary(t => t.Key, t => t.Value);
                tabs = tabs.Where(t => open.Contains(t.Key)).ToDictionary(t => t.Key, t => t.Value);
            }
        }
        if (Place is { } last && (next == last || next.Refines(last)))
        {
            if (next != last)
            {
                if (Desk == last) Desk = next;
                if (worked.TryGetValue(last, out var time))
                {
                    worked.Remove(last);
                    worked[next] = time;
                }
                Place = next;
            }
            Type(typed, now);
            return;
        }
        (Place, keys) = (next, 0);
    }

    public void Type(int typed, double now)
    {
        if (typed <= 0) return;
        keys += typed;
        if (keys >= Working) Work(now);
    }

    public void Talk(int agent, double now)
    {
        if (Place is not { Window: not 0 } next) return;
        if (next.Agent >= 0)
        {
            next.Agent = agent;
            Look(next, 0, now);
        }
        Work(now);
    }

    void Work(double now)
    {
        if (Place is not { } place) return;
        Forget(now);
        var since = worked.TryGetValue(place, out var before) ? before : double.NegativeInfinity;
        var others = worked.Count(w => w.Key != place && w.Value > since);
        worked[place] = now;
        if (place.Agent != 0) talked[place.Agent] = now;
        if (place == Desk) return;
        if (Desk is not { } last)
        {
            (Desk, Arrived) = (place, now);
            return;
        }
        (Desk, Lasted, Arrived) = (place, now - Arrived, now);
        if (Fried) return;
        hopTimes.Add(now);
        var pace = Lasted < 10 ? 1.3 : Lasted < Focus ? 1 : 0.8;
        var near = last.App != place.App || last.Agent != place.Agent ? 1 : last.Window != place.Window ? 0.5 : 0.35;
        Cook(HopHeat[Math.Min(others, HopHeat.Length - 1)] * pace * near);
    }

    public void Tick(double idle, double now)
    {
        var seconds = Math.Max(0, now - Now);
        var before = Idle;
        (Now, Idle) = (now, idle);
        if (Fried)
        {
            if (idle >= HandsOff)
            {
                (Heat, Fried, Desk, Arrived, Lasted, Caught, keys) = (0, false, null, now, 0, double.NegativeInfinity, 0);
                worked.Clear();
                talked.Clear();
                hopTimes.Clear();
            }
            else if (before >= 3 && idle < before) Caught = now;
            return;
        }
        Forget(now);
        var cooling = idle >= Away ? 1.2 : now - Arrived >= Focus ? 0.5 : 0.12;
        Heat = Math.Max(0, Heat - cooling * seconds);
    }

    public void Poke()
    {
        if (Fried) (Fried, Heat) = (false, 55);
        else Cook(12);
    }

    public void Take(Step step, double now)
    {
        if (step.Kind == StepKind.Poke) Poke();
        else Look(step.At, step.Keys, now);
        if (step.Kind == StepKind.Talk) Talk(step.To, now);
    }

    /// Moves every time in it to another computer's clock.
    public void Shift(double seconds)
    {
        Now += seconds;
        Arrived += seconds;
        Caught += seconds;
        worked = worked.ToDictionary(w => w.Key, w => w.Value + seconds);
        talked = talked.ToDictionary(t => t.Key, t => t.Value + seconds);
        hopTimes = hopTimes.Select(t => t + seconds).ToList();
    }

    void Cook(double amount)
    {
        Heat = Math.Min(100, Heat + amount);
        Fried = Heat >= 100;
    }

    void Forget(double now)
    {
        foreach (var old in worked.Where(w => now - w.Value >= Memory).ToList()) worked.Remove(old.Key);
        foreach (var old in talked.Where(t => now - t.Value >= HopMemory).ToList()) talked.Remove(old.Key);
        hopTimes.RemoveAll(t => now - t >= HopMemory);
    }

    // Written the way Swift writes it. A dictionary that isn't keyed by text or Int is a flat list there.

    public object ToJson()
    {
        var json = new Dictionary<string, object?>
        {
            ["heat"] = Heat, ["fried"] = Fried, ["arrived"] = Arrived, ["lasted"] = Lasted, ["idle"] = Idle, ["caught"] = Caught,
            ["now"] = Now, ["keys"] = keys, ["hopTimes"] = hopTimes,
            ["worked"] = worked.SelectMany(w => new object[] { w.Key.ToJson(), w.Value }).ToList(),
            ["talked"] = talked.SelectMany(t => new object[] { t.Key, t.Value }).ToList(),
            ["threads"] = threads.ToDictionary(t => Json.Text(t.Key), t => (object?)t.Value),
            ["tabs"] = tabs.ToDictionary(t => Json.Text(t.Key), t => (object?)t.Value),
        };
        if (Place is { } place) json["place"] = place.ToJson();
        if (Desk is { } desk) json["desk"] = desk.ToJson();
        return json;
    }

    public static Pan From(Json json)
    {
        var pan = new Pan(json["now"].Number)
        {
            Heat = json["heat"].Number, Fried = json["fried"].Bool, Arrived = json["arrived"].Number, Lasted = json["lasted"].Number,
            Idle = json["idle"].Number, Caught = json["caught"].Number, keys = (int)json["keys"].Number,
            Place = json.Has("place") ? BrainFried.Place.From(json["place"]) : null,
            Desk = json.Has("desk") ? BrainFried.Place.From(json["desk"]) : null,
            hopTimes = json["hopTimes"].List.Select(t => t.Number).ToList(),
        };
        var list = json["worked"].List;
        for (var i = 0; i + 1 < list.Count; i += 2) pan.worked[BrainFried.Place.From(list[i])] = list[i + 1].Number;
        list = json["talked"].List;
        for (var i = 0; i + 1 < list.Count; i += 2) pan.talked[(int)list[i].Number] = list[i + 1].Number;
        foreach (var (window, agent) in json["threads"].Pairs) pan.threads[long.Parse(window)] = (int)agent.Number;
        foreach (var (window, tab) in json["tabs"].Pairs) pan.tabs[long.Parse(window)] = (long)tab.Number;
        return pan;
    }
}
