using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using BrainFried;

// Repeats what the Mac's egg did in rules.json. See Tests/EggTests/WindowsTests.swift.

var failed = 0;
void Check(bool good, string what)
{
    if (good) return;
    failed++;
    if (failed <= 10) Console.WriteLine("✘ " + what);
}
bool Throws(Action act)
{
    try { act(); } catch (FormatException) { return true; }
    return false;
}

var recording = Json.Read(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "rules.json")));
var moves = recording["moves"].List;
var (pan, trace) = (new Pan(0), new Trace(0));
for (var i = 0; i < moves.Count; i++)
{
    var move = moves[i];
    var (now, idle) = (move["at"].Number, move["idle"].Number);
    pan.Tick(idle, now);
    if (move.Has("step")) pan.Take(Step.From(move["step"]), now);
    // Now and then it goes to the service and back, onto a clock that is far off.
    if (i % 7 == 0)
    {
        pan = Pan.From(Json.Read(Json.Write(pan.ToJson())));
        pan.Shift(1e6);
        pan.Shift(-1e6);
    }
    var egg = new[] { pan.Heat, pan.Fried ? 1 : 0, pan.Hops, pan.InPlay, pan.Agents, pan.Places(now), pan.Jumps(now), pan.Lasted };
    var wanted = move["egg"].List.Select(e => e.Number).ToArray();
    Check(egg.Zip(wanted, (a, b) => Math.Abs(a - b) < 1e-4).All(same => same), $"move {i}: {string.Join(" ", egg)}, not {string.Join(" ", wanted)}");
}
Check(moves.Count >= 900, "the recording is short");

// The pattern needs how much was scrolled, which the recording leaves out, so only those that don't.
(pan, trace) = (new Pan(0), new Trace(0));
var patterns = 0;
foreach (var move in moves)
{
    var (now, idle) = (move["at"].Number, move["idle"].Number);
    pan.Tick(idle, now);
    if (move.Has("step")) pan.Take(Step.From(move["step"]), now);
    trace.Add(idle < 60 ? pan.Place : null, new Hands((int)move["keys"].Number), now);
    var wanted = move["pattern"].List;
    if (wanted[0].String == "Just scrolling") continue;
    patterns++;
    var (name, detail) = trace.Pattern(pan, now);
    Check(name == wanted[0].String && detail == wanted[1].String, $"at {now}: {name}, {detail}, not {wanted[0].String}, {wanted[1].String}");
}
Check(patterns > 800, "too few patterns");

var invite = Invite.Read("brainfried://egg.example.com/#" + recording["key"].String)!;
Check(invite.Password == recording["password"].String, "the password differs");
Check(invite.Address.ToString() == "wss://egg.example.com/v1/egg", "wrong address");
Check(Invite.Read(invite.Url.Replace("egg.example.com", "localhost:8080"))!.Address.ToString() == "ws://localhost:8080/v1/egg", "wrong local address");
var steps = moves.Take(120).Where(m => m.Has("step")).Select(m => Step.From(m["step"])).ToList();
var hidden = recording["hidden"].List.Select(Step.From).ToList();
Check(steps.Count == hidden.Count && steps.Zip(hidden, (a, b) => invite.Hide(a, recording["computer"].String) == b).All(same => same), "names are hidden differently");
foreach (var bad in new[] { null, "", "https://egg.example.com/#" + recording["key"].String, "brainfried://egg.example.com/#short", "brainfried://user@egg.example.com/#" + recording["key"].String, invite.Url + "x" })
    Check(Invite.Read(bad) == null, "took a bad link: " + bad);

foreach (var bad in new[] { "", "{", "[1,]", "{\"a\":1,}", "nul", "1 2", "\"\\x\"", new string('[', 99), "--1" }) Check(Throws(() => Json.Read(bad)), "read bad JSON: " + bad);
Check(Json.Read(" { \"a\" : [ 1.5e2 , \"q\\\"\\u00e9\\n\", true, null ] } ")["a"].List[1].String == "q\"é\n", "misread text");
Check(Json.Write(new Dictionary<string, object?> { ["a\"\n"] = new List<object?> { 0.1, -3, double.NegativeInfinity } }) == "{\"a\\u0022\\u000a\":[0.1,-3,\"-inf\"]}", "miswrote text");

Console.WriteLine(failed == 0 ? $"✔ The same as the Mac over {moves.Count} moves and {patterns} patterns" : $"{failed} differences");
return failed == 0 ? 0 : 1;
