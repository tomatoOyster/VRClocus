using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using Microsoft.Win32;

namespace VrcClockInstaller
{
    internal static class Product
    {
        public const string DisplayName = "VRClocus";
        public const string Version = "2.1.2";
        public const string DefaultInstallDir = @"D:\VRClocus";
        public const string MainExeName = "VRClocus.exe";
        public const string LegacyMainExeName = "vrc_clock_gui.exe";
        public const string UninstallerExeName = "uninstall.exe";
        public const string ManifestFileName = "install-manifest.txt";
        public const string PayloadResourceName = "VrcClockPayload.zip";
        public const string UninstallRegistryPath = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\VrcClock";
        public const string StartMenuFolderName = "VRClocus";
        public const string StartMenuShortcutName = "VRClocus.lnk";
        public const string UninstallShortcutName = "卸载 VRClocus.lnk";
        public const string DesktopShortcutName = "VRClocus.lnk";
        public const string LegacyStartMenuFolderName = "VRC 报时器";
        public const string LegacyStartMenuShortcutName = "VRC 报时器.lnk";
        public const string LegacyUninstallShortcutName = "卸载 VRC 报时器.lnk";
        public const string LegacyDesktopShortcutName = "VRC 报时器.lnk";
    }

    internal static class ShortcutHelper
    {
        public static void CreateShortcut(
            string linkPath,
            string targetPath,
            string arguments,
            string workingDirectory,
            string description)
        {
            string parent = Path.GetDirectoryName(linkPath);
            if (!string.IsNullOrEmpty(parent))
            {
                Directory.CreateDirectory(parent);
            }

            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null)
            {
                throw new InvalidOperationException("系统缺少 WScript.Shell，无法创建快捷方式。");
            }

            object shell = Activator.CreateInstance(shellType);
            object shortcut = shellType.InvokeMember(
                "CreateShortcut",
                BindingFlags.InvokeMethod,
                null,
                shell,
                new object[] { linkPath });
            Type shortcutType = shortcut.GetType();

            SetProperty(shortcutType, shortcut, "TargetPath", targetPath);
            SetProperty(shortcutType, shortcut, "Arguments", arguments ?? string.Empty);
            SetProperty(shortcutType, shortcut, "WorkingDirectory", workingDirectory ?? string.Empty);
            SetProperty(shortcutType, shortcut, "Description", description ?? string.Empty);
            shortcutType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, new object[0]);
        }

        private static void SetProperty(Type type, object instance, string name, string value)
        {
            type.InvokeMember(
                name,
                BindingFlags.SetProperty,
                null,
                instance,
                new object[] { value });
        }

        public static void CreateInstallShortcuts(string installDir, bool createDesktopShortcut)
        {
            RemoveLegacyInstallShortcuts();
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            string folder = Path.Combine(programs, Product.StartMenuFolderName);
            Directory.CreateDirectory(folder);

            CreateShortcut(
                Path.Combine(folder, Product.StartMenuShortcutName),
                Path.Combine(installDir, Product.MainExeName),
                string.Empty,
                installDir,
                Product.DisplayName);
            CreateShortcut(
                Path.Combine(folder, Product.UninstallShortcutName),
                Path.Combine(installDir, Product.UninstallerExeName),
                string.Empty,
                installDir,
                "卸载 " + Product.DisplayName);

            string desktopLink = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
                Product.DesktopShortcutName);
            if (createDesktopShortcut)
            {
                CreateShortcut(
                    desktopLink,
                    Path.Combine(installDir, Product.MainExeName),
                    string.Empty,
                    installDir,
                    Product.DisplayName);
            }
            else if (File.Exists(desktopLink))
            {
                File.Delete(desktopLink);
            }
        }

        public static void RemoveInstallShortcuts()
        {
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            string folder = Path.Combine(programs, Product.StartMenuFolderName);
            if (Directory.Exists(folder))
            {
                string[] names = new string[]
                {
                    Product.StartMenuShortcutName,
                    Product.UninstallShortcutName
                };
                foreach (string name in names)
                {
                    string path = Path.Combine(folder, name);
                    if (File.Exists(path))
                    {
                        File.Delete(path);
                    }
                }

                if (Directory.GetFileSystemEntries(folder).Length == 0)
                {
                    Directory.Delete(folder);
                }
            }

            string desktopLink = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
                Product.DesktopShortcutName);
            if (File.Exists(desktopLink))
            {
                File.Delete(desktopLink);
            }

            RemoveLegacyInstallShortcuts();
        }

        public static void RemoveLegacyInstallShortcuts()
        {
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            string legacyFolder = Path.Combine(programs, Product.LegacyStartMenuFolderName);
            if (Directory.Exists(legacyFolder))
            {
                string[] legacyNames = new string[]
                {
                    Product.LegacyStartMenuShortcutName,
                    Product.LegacyUninstallShortcutName
                };
                foreach (string name in legacyNames)
                {
                    string path = Path.Combine(legacyFolder, name);
                    if (File.Exists(path))
                    {
                        File.Delete(path);
                    }
                }

                if (Directory.GetFileSystemEntries(legacyFolder).Length == 0)
                {
                    Directory.Delete(legacyFolder);
                }
            }

            string legacyDesktopLink = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
                Product.LegacyDesktopShortcutName);
            if (File.Exists(legacyDesktopLink))
            {
                File.Delete(legacyDesktopLink);
            }
        }

        public static void LaunchApplication(string installDir)
        {
            string exePath = Path.Combine(installDir, Product.MainExeName);
            try
            {
                ProcessStartInfo explorer = new ProcessStartInfo(
                    "explorer.exe",
                    "\"" + exePath + "\"");
                explorer.UseShellExecute = false;
                Process.Start(explorer);
            }
            catch
            {
                ProcessStartInfo direct = new ProcessStartInfo(exePath);
                direct.WorkingDirectory = installDir;
                direct.UseShellExecute = true;
                Process.Start(direct);
            }
        }
    }

    internal static class RegistryHelper
    {
        public static string GetInstalledDir()
        {
            using (RegistryKey key = Registry.CurrentUser.OpenSubKey(Product.UninstallRegistryPath))
            {
                if (key == null)
                {
                    return null;
                }

                return key.GetValue("InstallLocation") as string;
            }
        }

        public static void WriteUninstallEntry(string installDir, long estimatedBytes)
        {
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(Product.UninstallRegistryPath))
            {
                if (key == null)
                {
                    throw new InvalidOperationException("无法写入卸载注册信息。");
                }

                key.SetValue("DisplayName", Product.DisplayName);
                key.SetValue("DisplayVersion", Product.Version);
                key.SetValue("Publisher", "VRClocus");
                key.SetValue("InstallLocation", installDir);
                key.SetValue(
                    "UninstallString",
                    "\"" + Path.Combine(installDir, Product.UninstallerExeName) + "\"");
                key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                long kb = estimatedBytes / 1024;
                if (kb > int.MaxValue)
                {
                    kb = int.MaxValue;
                }

                if (kb < 0)
                {
                    kb = 0;
                }

                key.SetValue("EstimatedSize", (int)kb, RegistryValueKind.DWord);
            }
        }

        public static void RemoveUninstallEntry()
        {
            Registry.CurrentUser.DeleteSubKeyTree(Product.UninstallRegistryPath, false);
        }
    }
}
