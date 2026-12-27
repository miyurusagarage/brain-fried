using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Automation;

namespace BrainFried;

enum Kind { Plain, Chats, Tabs, Terminal }

/// Which chat, browser tab or terminal tab is in front. Windows needs no permission for it.
///
/// Claude and Codex name their window after the open chat. That name is turned into a number at
/// once and never kept. Of tabs it only sees that another one is open, never its title, its
/// address or the page.
sealed class Spots
{
    static readonly HashSet<string> Chatty = new() { "claude", "codex" };
    // Firefox slows down once anything looks at its tabs, so it is left alone.
    static readonly HashSet<string> Browsers = new() { "chrome", "msedge", "brave", "vivaldi", "chromium" };
    const double Longest = 15;

    readonly Dictionary<(int, int), int> chats = new();
    readonly Dictionary<int, int> open = new();

    readonly Dictionary<string, long> numbers = new();
    IntPtr window;
    AutomationElement? strip, tab;
    double next, wait;
    int isBusy;

    public static Kind KindOf(Front app) =>
        Chatty.Contains(app.Program) ? Kind.Chats : Browsers.Contains(app.Program) ? Kind.Tabs : app.Program == "windowsterminal" ? Kind.Terminal : Kind.Plain;

    /// A number below zero for the open chat, or 0. `byHand` is whether anyone could have
    /// switched since the last look. If not, a new name is the same chat, renamed.
    public int Chat(Front app, bool byHand)
    {
        var name = Title(app.Window);
        if (name == "") return 0;
        var scrambled = (app.Process, name.GetHashCode());
        if (!chats.TryGetValue(scrambled, out var chat) && (byHand || !open.TryGetValue(app.Process, out chat))) chat = -chats.Count - 1;
        chats[scrambled] = chat;
        return open[app.Process] = chat;
    }

    /// Agents put a mark in front of a terminal's title: ✳ while they wait, dots that turn while
    /// they work. Only that first character is looked at, after the "Administrator: " that Windows
    /// puts in front of some.
    public static bool HasAgent(Front terminal)
    {
        var title = Title(terminal.Window);
        var colon = title.IndexOf(": ", StringComparison.Ordinal);
        return IsMark(title) || colon is > 0 and < 24 && IsMark(title.Substring(colon + 1).TrimStart());
    }

    static bool IsMark(string title) => title.Length > 0 && title[0] is >= '\u2720' and <= '\u274b' or >= '\u2800' and <= '\u28ff';

    static string Title(IntPtr window)
    {
        var title = new StringBuilder(512);
        Native.GetWindowText(window, title, title.Capacity);
        return title.ToString();
    }

    /// A number for the front tab that stays the same for as long as the tab is open, or 0. Apps
    /// can be slow to answer, so it asks from the background, and doesn't ask twice.
    public async Task<long> Tab(IntPtr of, double now)
    {
        if (Interlocked.Exchange(ref isBusy, 1) == 1) return 0;
        try { return await Task.Run(() => Find(of, now)); }
        finally { isBusy = 0; }
    }

    long Find(IntPtr of, double now)
    {
        if (of != window) (window, strip, tab, next, wait) = (of, null, null, 0, 1);
        try
        {
            // Usually it is still the same tab, and asking that is quick.
            if (tab != null && IsPicked(tab)) return Number(tab);
            // A window that is still opening has no tabs yet, so it soon tries again.
            if (strip == null && now >= next)
            {
                next = now + wait;
                wait = Math.Min(Longest, wait * 2);
                strip = Strip(AutomationElement.FromHandle(of));
            }
            tab = strip?.FindFirst(TreeScope.Descendants, new AndCondition(
                new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.TabItem),
                new PropertyCondition(SelectionItemPattern.IsSelectedProperty, true)));
            return tab == null ? 0 : Number(tab);
        }
        catch (Exception error) when (error is ElementNotAvailableException or COMException or TimeoutException or InvalidOperationException or ArgumentException)
        {
            // Closed, or not in the mood.
            (strip, tab) = (null, null);
            return 0;
        }
    }

    long Number(AutomationElement tab)
    {
        var id = string.Join(".", tab.GetRuntimeId());
        return numbers.TryGetValue(id, out var known) ? known : numbers[id] = numbers.Count + 1;
    }

    static bool IsPicked(AutomationElement tab) => tab.GetCurrentPropertyValue(SelectionItemPattern.IsSelectedProperty) is true;

    /// Whatever holds the tabs. Never looks inside a page.
    static AutomationElement? Strip(AutomationElement window)
    {
        var queue = new Queue<AutomationElement>();
        queue.Enqueue(window);
        for (var seen = 0; queue.Count > 0 && seen < 300; seen++)
        {
            var element = queue.Dequeue();
            var kind = element.Current.ControlType;
            if (kind == ControlType.Tab) return element;
            if (kind == ControlType.Document) continue;
            for (var child = TreeWalker.ControlViewWalker.GetFirstChild(element); child != null; child = TreeWalker.ControlViewWalker.GetNextSibling(child))
                queue.Enqueue(child);
        }
        return null;
    }
}
