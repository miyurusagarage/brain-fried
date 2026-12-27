using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace BrainFried;

/// Just enough JSON to talk to the service. Anything unexpected throws a FormatException.
sealed class Json
{
    readonly object? value;
    Json(object? value) => this.value = value;

    public double Number => value switch
    {
        double number => number,
        // JSON has no infinity, so the service spells it out.
        "inf" => double.PositiveInfinity, "-inf" => double.NegativeInfinity, "nan" => double.NaN,
        _ => throw new FormatException(),
    };
    public string String => value as string ?? throw new FormatException();
    public bool Bool => value as bool? ?? throw new FormatException();
    public List<Json> List => (value as List<object?> ?? throw new FormatException()).Select(v => new Json(v)).ToList();
    public IEnumerable<(string, Json)> Pairs => Object.Select(p => (p.Key, new Json(p.Value)));
    public Json this[string key] => new(Object.TryGetValue(key, out var found) ? found : throw new FormatException());
    public bool Has(string key) => Object.TryGetValue(key, out var found) && found != null;
    Dictionary<string, object?> Object => value as Dictionary<string, object?> ?? throw new FormatException();

    public static string Text(IFormattable value) => value.ToString(value is double ? "r" : null, CultureInfo.InvariantCulture);

    public static string Write(object? value)
    {
        var text = new StringBuilder();
        Write(value, text);
        return text.ToString();
    }

    static void Write(object? value, StringBuilder to)
    {
        switch (value)
        {
            case null: to.Append("null"); break;
            case bool yes: to.Append(yes ? "true" : "false"); break;
            case double number when double.IsNaN(number) || double.IsInfinity(number):
                to.Append(double.IsNaN(number) ? "\"nan\"" : number > 0 ? "\"inf\"" : "\"-inf\"");
                break;
            case string text:
                to.Append('"');
                foreach (var c in text)
                    if (c is '"' or '\\' || c < ' ') to.Append("\\u").Append(((int)c).ToString("x4"));
                    else to.Append(c);
                to.Append('"');
                break;
            case IFormattable number: to.Append(Text(number)); break;
            case Dictionary<string, object?> pairs:
                to.Append('{');
                foreach (var pair in pairs)
                {
                    if (to[to.Length - 1] != '{') to.Append(',');
                    Write(pair.Key, to);
                    to.Append(':');
                    Write(pair.Value, to);
                }
                to.Append('}');
                break;
            case IEnumerable list:
                to.Append('[');
                foreach (var item in list)
                {
                    if (to[to.Length - 1] != '[') to.Append(',');
                    Write(item, to);
                }
                to.Append(']');
                break;
            default: throw new FormatException();
        }
    }

    public static Json Read(string text)
    {
        var at = 0;
        var json = new Json(Read(text, ref at, 0));
        Skip(text, ref at);
        return at == text.Length ? json : throw new FormatException();
    }

    static object? Read(string text, ref int at, int depth)
    {
        if (depth > 32) throw new FormatException();
        Skip(text, ref at);
        switch (Peek(text, at))
        {
            case '{':
                var pairs = new Dictionary<string, object?>();
                for (at++; !Ends(text, ref at, '}', pairs.Count > 0);)
                {
                    Skip(text, ref at);
                    var key = ReadString(text, ref at);
                    Skip(text, ref at);
                    Expect(text, ref at, ":");
                    pairs[key] = Read(text, ref at, depth + 1);
                }
                return pairs;
            case '[':
                var list = new List<object?>();
                for (at++; !Ends(text, ref at, ']', list.Count > 0);) list.Add(Read(text, ref at, depth + 1));
                return list;
            case '"': return ReadString(text, ref at);
            case 't': Expect(text, ref at, "true"); return true;
            case 'f': Expect(text, ref at, "false"); return false;
            case 'n': Expect(text, ref at, "null"); return null;
            default:
                var start = at;
                while (at < text.Length && "+-.0123456789eE".IndexOf(text[at]) >= 0) at++;
                return double.Parse(text.Substring(start, at - start), NumberStyles.Float, CultureInfo.InvariantCulture);
        }
    }

    static bool Ends(string text, ref int at, char end, bool isLater)
    {
        Skip(text, ref at);
        if (Peek(text, at) == end)
        {
            at++;
            return true;
        }
        if (isLater) Expect(text, ref at, ",");
        return false;
    }

    static string ReadString(string text, ref int at)
    {
        Expect(text, ref at, "\"");
        var read = new StringBuilder();
        while (Peek(text, at) is var c && c != '"')
        {
            at++;
            if (c != '\\')
            {
                read.Append(c);
                continue;
            }
            var escaped = Peek(text, at++);
            if (escaped == 'u' && at + 4 <= text.Length)
            {
                read.Append((char)int.Parse(text.Substring(at, 4), NumberStyles.HexNumber, CultureInfo.InvariantCulture));
                at += 4;
            }
            else read.Append(escaped switch { 'n' => '\n', 't' => '\t', 'r' => '\r', 'b' => '\b', 'f' => '\f', '"' or '\\' or '/' => escaped, _ => throw new FormatException() });
        }
        at++;
        return read.ToString();
    }

    static char Peek(string text, int at) => at < text.Length ? text[at] : throw new FormatException();
    static void Skip(string text, ref int at) { while (at < text.Length && " \t\r\n".IndexOf(text[at]) >= 0) at++; }
    static void Expect(string text, ref int at, string word)
    {
        if (string.CompareOrdinal(text, at, word, 0, word.Length) != 0) throw new FormatException();
        at += word.Length;
    }
}
