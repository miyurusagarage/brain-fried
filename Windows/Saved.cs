using System;
using Microsoft.Win32;

namespace BrainFried;

/// The few things that outlive the app, in the registry of the person who runs it.
static class Saved
{
    const string Key = @"HKEY_CURRENT_USER\Software\Brain Fried";

    public static string? Text(string name) => Registry.GetValue(Key, name, null) as string;

    public static void Set(string name, string? value)
    {
        if (value != null) Registry.SetValue(Key, name, value);
        else
        {
            using var key = Registry.CurrentUser.CreateSubKey(@"Software\Brain Fried");
            key.DeleteValue(name, false);
        }
    }

    /// Has Windows bring invites here, wherever the app was put.
    public static void WelcomeInvites(string app)
    {
        const string scheme = @"HKEY_CURRENT_USER\Software\Classes\brainfried";
        var command = $"\"{app}\" \"%1\"";
        if (Registry.GetValue(scheme + @"\shell\open\command", "", null) as string == command) return;
        Registry.SetValue(scheme, "", "URL:Brain Fried");
        Registry.SetValue(scheme, "URL Protocol", "");
        Registry.SetValue(scheme + @"\shell\open\command", "", command);
    }

    /// Windows 11 hides new icons behind an arrow, where nobody would see it fry. This puts it by
    /// the clock, once: whoever moves it afterwards has the last word. True when there is no more to do.
    public static bool ShowIcon(string app)
    {
        using var icons = Registry.CurrentUser.OpenSubKey(@"Control Panel\NotifyIconSettings");
        if (icons == null) return true;
        foreach (var name in icons.GetSubKeyNames())
        {
            using var icon = icons.OpenSubKey(name, true);
            if (!string.Equals(icon?.GetValue("ExecutablePath") as string, app, StringComparison.OrdinalIgnoreCase)) continue;
            if (icon!.GetValue("IsPromoted") == null) icon.SetValue("IsPromoted", 1, RegistryValueKind.DWord);
            return true;
        }
        return false;
    }
}
