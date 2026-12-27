using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace BrainFried;

enum StepKind { Look, Talk, Poke }

/// Something a person did.
record struct Step(StepKind Kind, Place At = default, int Keys = 0, int To = 0)
{
    public static Step Look(Place at, int keys) => new(StepKind.Look, at, keys);
    public static Step Talk(int to, Place at) => new(StepKind.Talk, at, 0, to);
    public static readonly Step Poke = new(StepKind.Poke);

    public readonly object ToJson() => Kind switch
    {
        StepKind.Look => One("look", new() { ["at"] = At.ToJson(), ["keys"] = Keys }),
        StepKind.Talk => One("talk", new() { ["to"] = To, ["at"] = At.ToJson() }),
        _ => One("poke", new()),
    };
    static object One(string name, Dictionary<string, object?> values) => new Dictionary<string, object?> { [name] = values };

    public static Step From(Json json)
    {
        if (json.Has("look")) return Look(Place.From(json["look"]["at"]), (int)json["look"]["keys"].Number);
        if (json.Has("talk")) return Talk((int)json["talk"]["to"].Number, Place.From(json["talk"]["at"]));
        return json.Has("poke") ? Poke : throw new FormatException();
    }
}

/// What a computer tells the service. The fields are explained in Share.swift.
sealed class Message(int number, double? idle = null, Step? step = null, Pan? egg = null)
{
    public int Number => number;
    public Step? Step => step;

    public string Write()
    {
        var json = new Dictionary<string, object?> { ["number"] = number };
        if (idle != null) json["idle"] = idle;
        if (step != null) json["step"] = step.Value.ToJson();
        if (egg != null) json["egg"] = egg.ToJson();
        return Json.Write(json);
    }
}

/// What the service tells every computer.
sealed class Update
{
    public Pan Pan = null!;
    public int Heard;
    public List<(string Kind, double Touched)> Others = new();

    /// On this computer's clock.
    public static Update Read(string text, double clock)
    {
        var json = Json.Read(text);
        var shift = clock - json["now"].Number;
        var pan = Pan.From(json["pan"]);
        pan.Shift(shift);
        return new Update
        {
            Pan = pan, Heard = (int)json["heard"].Number,
            Others = json["others"].List.Select(o => (o["kind"].String, o["touched"].Number + shift)).ToList(),
        };
    }
}

/// A link that lets a computer share an egg: brainfried://egg.example.com/#key
sealed class Invite
{
    public string Url { get; }
    public string Host { get; }
    readonly string port;
    readonly byte[] key;

    Invite(Match match) => (Url, Host, port, key) = (match.Value, match.Groups[1].Value, match.Groups[2].Value, Encoding.UTF8.GetBytes(match.Groups[3].Value));

    public static Invite? Read(string? url)
    {
        var match = Regex.Match(url?.Trim() ?? "", @"^brainfried://([A-Za-z0-9.-]+)(:\d{1,5})?/?#([A-Za-z0-9_-]{43})$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        return match.Success ? new Invite(match) : null;
    }

    /// Always encrypted, except to a service on this computer.
    public Uri Address => new($"{(Host is "localhost" or "127.0.0.1" ? "ws" : "wss")}://{Host}{port}/v1/egg");

    /// What the service gets to see in place of the key, so it can't undo `Hide`.
    public string Password => string.Concat(Digest("password").Select(b => b.ToString("x2")));

    /// The same step, without a name or number that means anything outside this computer.
    public Step Hide(Step step, string computer)
    {
        if (step.Kind == StepKind.Poke) return step;
        long Number(string kind, long value, ulong limit)
        {
            if (value == 0) return 0;
            var hidden = Digest($"{computer} {kind} {value}").Take(8).Aggregate(0UL, (sum, b) => sum << 8 | b) % (limit - 1) + 1;
            return value < 0 ? -(long)hidden : (long)hidden;
        }
        int Agent(int agent) => (int)Number("agent", agent, 1UL << 31);
        var at = step.At;
        step.At = new Place(
            Convert.ToBase64String(Digest("app " + at.App), 0, 9), Number("window", at.Window, 1UL << 53), Number("tab", at.Tab, 1UL << 53), Agent(at.Agent));
        step.To = Agent(step.To);
        return step;
    }

    byte[] Digest(string text)
    {
        using var hash = new HMACSHA256(key);
        return hash.ComputeHash(Encoding.UTF8.GetBytes(text));
    }
}
