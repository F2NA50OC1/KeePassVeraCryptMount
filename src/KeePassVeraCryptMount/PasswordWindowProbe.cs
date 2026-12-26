/*
  Plugin for KeePass Password Safe - The Open-Source Password Manager
  KeePassVeraCryptMount
  Copyright (C) 2015-2017 Frédéric Bourqui
  Copyright (C) 2026 KeePassVeraCryptMount contributors

  fork of:
  KeePassTrueCryptMount
  Copyright (C) 2010-2013 Patrick Schaller

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

// =================================================================================================
// PasswordWindowProbe.cs - "is VeraCrypt's password window in front and ready for typing?"
// -------------------------------------------------------------------------------------------------
// PendingAutoType asks this before typing starts. The focus can still change after a check; see
// TypingSafeguards for the checks during typing.
//
// WINDOWS (WindowsProbe; VeraCrypt source: src/Mount/Mount.rc IDD_PASSWORD_DLG, PasswordDlgProc)
//   VeraCrypt's password window = a visible dialog box (class "#32770") of the process the plugin
//   started that has VeraCrypt's password field (control ID IDC_PASSWORD = 1035, class "Edit") and
//   its KDF list (IDC_PKCS5_PRF_ID = 5127, class "ComboBox"). Both IDs are the same in every
//   VeraCrypt from 1.19 to 1.26.31 (src/Mount/Resource.h, src/Common/Resource.h).
//   Ready = it is the foreground window and the keyboard focus (GetGUIThreadInfo) is in exactly
//   that password field. VeraCrypt puts the focus there itself (PasswordDlgProc, WM_INITDIALOG).
//   Not accepted when typing starts:
//     * message boxes, e.g. "The volume is already mounted";
//     * the security token PIN dialog (IDD_TOKEN_PASSWORD). With token key files and VeraCrypt's
//       password cache, VeraCrypt can ask for the PIN before the password; typing the volume
//       password there would also count as a wrong PIN on the token;
//     * the PIM field and every other control of the password dialog;
//     * VeraCrypt's other windows (main window with its volume path field, Mount Options).
//   Control IDs and class names are not translated, so this works for VeraCrypt in every language.
//   A password window on another desktop (Secure Desktop) cannot be checked, so nothing is typed.
//
// LINUX (XDoToolProbe, using xdotool, which KeePass' Auto-Type on Linux needs too)
//   VeraCrypt's password window = a visible window of that process (_NET_WM_PID) with the volume
//   path in its title (VeraCrypt source: src/Main/Forms/MountOptionsDialog.cpp). Every translation
//   contains the path. VeraCrypt 1.26.31 and later shorten a long path; TitleNamesVolume knows
//   the shortened forms.
//   Ready = it is both the active window (what the window manager reports) and the window with
//   the keyboard focus (where keys really go; the two differ for a moment while windows are
//   switched). X11 does not report which control of a window has the focus.
//   VeraCrypt's other windows have titles without the path and are not accepted: message boxes,
//   e.g. "The volume ... is already mounted", which can appear instead of the password window,
//   and the token PIN and administrator prompts, which follow it (VeraCrypt source:
//   src/Main/GraphicUserInterface.cpp, MountVolumeInternal). The title is not meant to tell volumes
//   apart: the plugin started this process for this one volume.
//   Wayland: KeePass/xdotool see only XWayland windows; MountController starts VeraCrypt with
//   GDK_BACKEND=x11 for that reason.
//   "No active window" is not an error: xdotool reports it while windows are switched, on Wayland
//   while a native Wayland program is in front, and with a window manager that does not report the
//   active window. The password window then counts as not ready, and PendingAutoType keeps checking
//   until the timeout.
// =================================================================================================

namespace KeePassVeraCryptMount
{
    using System;
    using System.Collections.Generic;
    using System.Globalization;
    using System.Runtime.InteropServices;

    using KeePassLib.Native;

    internal enum ProbeState
    {
        /// <summary>The VeraCrypt process shows no password window (yet).</summary>
        NotFound,

        /// <summary>VeraCrypt shows its password window, but it is not (yet) the active window ready for typing.</summary>
        FoundNotReady,

        /// <summary>The password window is the active window with the keyboard focus (Windows: in its password field).</summary>
        Ready,

        /// <summary>Linux: xdotool, which checks the windows, cannot be run.</summary>
        Unsupported,
    }

    /// <summary>Recognizes the password window of the VeraCrypt process the plugin started.</summary>
    internal interface IPasswordWindowProbe
    {
        ProbeState Probe(int processId, out IntPtr window);

        /// <summary>Asks the system once to bring the window to the front.</summary>
        void Activate(IntPtr window);

        /// <summary>Checked again immediately before KeePass types the first key.</summary>
        bool IsStillReady(int processId, IntPtr window);

        /// <summary>
        /// The title of the password window as KeePass sees it (KeePass stops typing at any other title).
        /// Empty if it cannot be read or, on Linux, does not name the volume.
        /// </summary>
        string GetTitle(IntPtr window);
    }

    internal static class PasswordWindowProbe
    {
        /// <param name="volume">The volume path passed to VeraCrypt (used on Linux only).</param>
        public static IPasswordWindowProbe ForCurrentPlatform(string volume)
        {
            return Platform.IsUnix ? (IPasswordWindowProbe)new XDoToolProbe(volume) : new WindowsProbe();
        }
    }

    /// <summary>Windows: see the file header.</summary>
    internal sealed class WindowsProbe : IPasswordWindowProbe
    {
        /// <summary>VeraCrypt's password field: IDC_PASSWORD in src/Mount/Resource.h.</summary>
        internal const int PasswordFieldId = 1035;

        /// <summary>KDF list of VeraCrypt's password dialog: IDC_PKCS5_PRF_ID in src/Common/Resource.h.</summary>
        internal const int KdfListId = 5127;

        public ProbeState Probe(int processId, out IntPtr window)
        {
            window = IntPtr.Zero;
            List<IntPtr> dialogs = FindDialogs(processId);
            if (dialogs.Count == 0)
            {
                return ProbeState.NotFound;
            }

            foreach (IntPtr dialog in dialogs)
            {
                if (IsReady(processId, dialog))
                {
                    window = dialog;
                    return ProbeState.Ready;
                }
            }

            window = dialogs[0];
            return ProbeState.FoundNotReady;
        }

        public void Activate(IntPtr window)
        {
            NativeMethods.SetForegroundWindow(window);
        }

        public bool IsStillReady(int processId, IntPtr window)
        {
            return IsReady(processId, window);
        }

        public string GetTitle(IntPtr window)
        {
            return NativeMethods.GetWindowTextOf(window);
        }

        private static bool IsReady(int processId, IntPtr dialog)
        {
            if (NativeMethods.GetForegroundWindow() != dialog)
            {
                return false;
            }

            int owner;
            int threadId = NativeMethods.GetWindowThreadProcessId(dialog, out owner);
            if (threadId == 0 || owner != processId)
            {
                return false;
            }

            if (!NativeMethods.IsWindowVisible(dialog) || !NativeMethods.IsWindowEnabled(dialog))
            {
                return false;
            }

            IntPtr passwordField = GetControl(dialog, PasswordFieldId, "Edit");
            if (passwordField == IntPtr.Zero ||
                !NativeMethods.IsWindowVisible(passwordField) || !NativeMethods.IsWindowEnabled(passwordField))
            {
                return false;
            }

            var info = new NativeMethods.GUITHREADINFO();
            info.cbSize = Marshal.SizeOf(typeof(NativeMethods.GUITHREADINFO));
            if (!NativeMethods.GetGUIThreadInfo(threadId, ref info))
            {
                return false;
            }

            return info.hwndFocus == passwordField;
        }

        /// <summary>
        /// Visible dialog boxes of the process that have VeraCrypt's password field and KDF list
        /// (message boxes, the token PIN dialog and VeraCrypt's other windows are ignored).
        /// </summary>
        private static List<IntPtr> FindDialogs(int processId)
        {
            var result = new List<IntPtr>();
            NativeMethods.EnumWindowsProc callback = delegate(IntPtr hWnd, IntPtr lParam)
            {
                int owner;
                NativeMethods.GetWindowThreadProcessId(hWnd, out owner);
                if (owner == processId && NativeMethods.IsWindowVisible(hWnd) &&
                    NativeMethods.GetClassNameOf(hWnd) == "#32770" &&
                    GetControl(hWnd, PasswordFieldId, "Edit") != IntPtr.Zero &&
                    GetControl(hWnd, KdfListId, "ComboBox") != IntPtr.Zero)
                {
                    result.Add(hWnd);
                }

                return true;
            };

            NativeMethods.EnumWindows(callback, IntPtr.Zero);
            GC.KeepAlive(callback);
            return result;
        }

        /// <summary>The dialog's control with this ID if it has the expected class, otherwise IntPtr.Zero.</summary>
        private static IntPtr GetControl(IntPtr dialog, int id, string className)
        {
            IntPtr control = NativeMethods.GetDlgItem(dialog, id);
            return control != IntPtr.Zero &&
                   string.Equals(NativeMethods.GetClassNameOf(control), className, StringComparison.OrdinalIgnoreCase)
                ? control
                : IntPtr.Zero;
        }
    }

    /// <summary>Linux (X11, xdotool): see the file header.</summary>
    internal sealed class XDoToolProbe : IPasswordWindowProbe
    {
        /// <summary>
        /// VeraCrypt omits the folder only if the file name nearly fills the title bar. A shorter
        /// name without its folder does not count: it could be a word in the title of another window.
        /// </summary>
        private const int MinLengthWithoutFolder = 16;

        /// <summary>A shortened file name must show at least this many characters at each end.</summary>
        private const int MinVisibleAtEachEnd = 4;

        /// <summary>
        /// The ellipsis VeraCrypt puts in place of the omitted text, as KeePass reads it from xdotool.
        /// Without a UTF-8 locale, Mono turns each of its three bytes into a question mark.
        /// </summary>
        private static readonly string[] Ellipsis = { "\u2026", "???" };

        private readonly string volume;

        /// <param name="volume">The volume path passed to VeraCrypt.</param>
        public XDoToolProbe(string volume)
        {
            this.volume = volume;
        }

        /// <summary>
        /// True if the title contains the volume path the way VeraCrypt writes it into the title of its
        /// password window: complete, or shortened (VeraCrypt 1.26.31 and later) to "/fol[...]/name",
        /// "name" or "na[...]me", where [...] is an ellipsis.
        /// </summary>
        internal static bool TitleNamesVolume(string title, string volume)
        {
            if (string.IsNullOrEmpty(title) || string.IsNullOrEmpty(volume))
            {
                return false;
            }

            string name = volume.Substring(volume.LastIndexOf('/') + 1);
            bool isLong = name.Length >= MinLengthWithoutFolder;
            if (Contains(title, volume) || (isLong && Contains(title, name)))
            {
                return true;
            }

            foreach (string ellipsis in Ellipsis)
            {
                if (name.Length > 0 && Contains(title, ellipsis + "/" + name))
                {
                    return true;
                }

                // "na[...]me": directly before the ellipsis the beginning of the name, directly after it the end.
                bool beginning = false;
                bool end = false;
                for (int length = MinVisibleAtEachEnd; length < name.Length; length++)
                {
                    beginning |= Contains(title, name.Substring(0, length) + ellipsis);
                    end |= Contains(title, ellipsis + name.Substring(name.Length - length));
                }

                if (isLong && beginning && end)
                {
                    return true;
                }
            }

            return false;
        }

        public ProbeState Probe(int processId, out IntPtr window)
        {
            window = IntPtr.Zero;
            string found = Run("search --onlyvisible --pid " + processId.ToString(CultureInfo.InvariantCulture));
            if (found == null)
            {
                return ProbeState.Unsupported;
            }

            List<long> windows = ParseIds(found).FindAll(this.IsPasswordWindow);
            if (windows.Count == 0)
            {
                return ProbeState.NotFound;
            }

            long active = ActiveWindow();
            if (windows.Contains(active) && FocusWindow() == active)
            {
                window = new IntPtr(active);
                return ProbeState.Ready;
            }

            window = new IntPtr(windows[windows.Count - 1]);
            return ProbeState.FoundNotReady;
        }

        public void Activate(IntPtr window)
        {
            Run("windowactivate " + window.ToInt64().ToString(CultureInfo.InvariantCulture));
        }

        public bool IsStillReady(int processId, IntPtr window)
        {
            if (ActiveWindow() != window.ToInt64() || FocusWindow() != window.ToInt64())
            {
                return false;
            }

            string pid = Run("getwindowpid " + window.ToInt64().ToString(CultureInfo.InvariantCulture));
            int owner;
            return pid != null && int.TryParse(pid.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out owner) &&
                   owner == processId;
        }

        public string GetTitle(IntPtr window)
        {
            string name = Run("getwindowname " + window.ToInt64().ToString(CultureInfo.InvariantCulture));
            string title = (name ?? string.Empty).Trim('\r', '\n');
            return TitleNamesVolume(title, this.volume) ? title : string.Empty;
        }

        private bool IsPasswordWindow(long id)
        {
            return this.GetTitle(new IntPtr(id)).Length > 0;
        }

        private static bool Contains(string title, string text)
        {
            return title.IndexOf(text, StringComparison.Ordinal) >= 0;
        }

        private static long ActiveWindow()
        {
            return ParseId(Run("getactivewindow"));
        }

        /// <summary>The top-level window that has the keyboard focus.</summary>
        private static long FocusWindow()
        {
            return ParseId(Run("getwindowfocus"));
        }

        private static long ParseId(string text)
        {
            long id;
            if (text != null && long.TryParse(text.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out id))
            {
                return id;
            }

            return -1;
        }

        private static List<long> ParseIds(string text)
        {
            var ids = new List<long>();
            foreach (string line in text.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
            {
                long id;
                if (long.TryParse(line.Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out id))
                {
                    ids.Add(id);
                }
            }

            return ids;
        }

        /// <summary>Returns xdotool's output, or null if xdotool could not be run.</summary>
        private static string Run(string arguments)
        {
            try
            {
                return NativeLib.RunConsoleApp("xdotool", arguments);
            }
            catch (Exception)
            {
                return null;
            }
        }
    }
}
