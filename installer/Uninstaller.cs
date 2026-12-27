using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace VrcClockInstaller
{
    internal static class UninstallerProgram
    {
        [STAThread]
        private static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            if (args.Length >= 2 && args[0] == "--run")
            {
                try
                {
                    Thread.Sleep(600);
                    UninstallEngine.Run(args[1]);
                }
                finally
                {
                    UninstallEngine.ScheduleSelfDelete(Application.ExecutablePath);
                }

                return;
            }

            Application.Run(new UninstallForm());
        }
    }

    internal sealed class UninstallForm : Form
    {
        private static readonly Color Accent = Color.FromArgb(79, 70, 229);
        private static readonly Color Ink = Color.FromArgb(24, 32, 51);
        private static readonly Color Muted = Color.FromArgb(102, 112, 133);
        private static readonly Color Border = Color.FromArgb(228, 231, 236);

        public UninstallForm()
        {
            Text = "卸载 VRClocus";
            ClientSize = new Size(480, 232);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowIcon = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.White;
            AutoScaleMode = AutoScaleMode.Dpi;
            AutoScaleDimensions = new SizeF(96F, 96F);
            Font = new Font("Microsoft YaHei UI", 9.5F, FontStyle.Regular, GraphicsUnit.Point);

            Label title = new Label();
            title.Text = "卸载 VRClocus";
            title.ForeColor = Ink;
            title.Font = new Font("Microsoft YaHei UI", 16F, FontStyle.Bold, GraphicsUnit.Point);
            title.AutoSize = true;
            title.Location = new Point(24, 22);
            Controls.Add(title);

            Label description = new Label();
            description.Text = "将移除程序文件、开始菜单和桌面快捷方式，\n以及本程序的卸载记录。是否继续？";
            description.ForeColor = Muted;
            description.AutoSize = true;
            description.Location = new Point(26, 74);
            Controls.Add(description);

            Label note = new Label();
            note.Text = "卸载前请先退出正在运行的 VRClocus。";
            note.ForeColor = Muted;
            note.Font = new Font(Font.FontFamily, 8.5F, FontStyle.Regular, GraphicsUnit.Point);
            note.AutoSize = true;
            note.Location = new Point(26, 128);
            Controls.Add(note);

            Button cancelButton = new Button();
            cancelButton.Text = "取消";
            cancelButton.Location = new Point(252, 174);
            cancelButton.Size = new Size(96, 34);
            cancelButton.BackColor = Color.White;
            cancelButton.ForeColor = Ink;
            cancelButton.FlatStyle = FlatStyle.Flat;
            cancelButton.FlatAppearance.BorderColor = Border;
            cancelButton.DialogResult = DialogResult.Cancel;
            Controls.Add(cancelButton);

            Button uninstallButton = new Button();
            uninstallButton.Text = "卸载";
            uninstallButton.Location = new Point(358, 174);
            uninstallButton.Size = new Size(96, 34);
            uninstallButton.BackColor = Accent;
            uninstallButton.ForeColor = Color.White;
            uninstallButton.FlatStyle = FlatStyle.Flat;
            uninstallButton.FlatAppearance.BorderSize = 0;
            uninstallButton.Font = new Font(Font, FontStyle.Bold);
            uninstallButton.Click += OnUninstallClick;
            Controls.Add(uninstallButton);

            AcceptButton = uninstallButton;
            CancelButton = cancelButton;
        }

        private void OnUninstallClick(object sender, EventArgs e)
        {
            if (Process.GetProcessesByName(
                    Path.GetFileNameWithoutExtension(Product.MainExeName)).Length > 0
                || Process.GetProcessesByName(
                    Path.GetFileNameWithoutExtension(Product.LegacyMainExeName)).Length > 0)
            {
                MessageBox.Show(
                    this,
                    "请先退出正在运行的 VRClocus，然后再卸载。",
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            string installDir = Path.GetDirectoryName(Application.ExecutablePath);
            string tempExe = Path.Combine(
                Path.GetTempPath(),
                "vrc_clock_uninstall_" + Guid.NewGuid().ToString("N") + ".exe");
            try
            {
                File.Copy(Application.ExecutablePath, tempExe, true);
                ProcessStartInfo info = new ProcessStartInfo(
                    tempExe,
                    "--run \"" + installDir + "\"");
                info.UseShellExecute = false;
                info.WorkingDirectory = Path.GetTempPath();
                Process.Start(info);
                Close();
            }
            catch (Exception ex)
            {
                try
                {
                    if (File.Exists(tempExe))
                    {
                        File.Delete(tempExe);
                    }
                }
                catch
                {
                }

                MessageBox.Show(
                    this,
                    "无法启动卸载程序：\n\n" + ex.Message,
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
            }
        }
    }

    internal static class UninstallEngine
    {
        public static void Run(string installDir)
        {
            string fullDir;
            try
            {
                fullDir = Path.GetFullPath(installDir).TrimEnd(
                    Path.DirectorySeparatorChar,
                    Path.AltDirectorySeparatorChar);
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "卸载路径无效：\n\n" + ex.Message,
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            string manifestPath = Path.Combine(fullDir, Product.ManifestFileName);
            if (!File.Exists(manifestPath))
            {
                MessageBox.Show(
                    "找不到安装记录，无法卸载。\n\n" + manifestPath,
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            string[] entries;
            try
            {
                entries = File.ReadAllLines(manifestPath, Encoding.UTF8);
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "无法读取安装记录：\n\n" + ex.Message,
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            List<string> errors = new List<string>();
            string prefix = fullDir + Path.DirectorySeparatorChar;
            foreach (string raw in entries)
            {
                string relative = raw.Trim();
                if (relative.Length == 0)
                {
                    continue;
                }

                string destination;
                try
                {
                    destination = Path.GetFullPath(Path.Combine(fullDir, relative));
                }
                catch (Exception ex)
                {
                    errors.Add(relative + "：" + ex.Message);
                    continue;
                }

                if (!destination.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                {
                    errors.Add("安装记录中包含无效路径：" + relative);
                    continue;
                }

                if (!File.Exists(destination))
                {
                    continue;
                }

                try
                {
                    File.Delete(destination);
                }
                catch (Exception ex)
                {
                    errors.Add(Path.GetFileName(destination) + "：" + ex.Message);
                }
            }

            if (errors.Count > 0)
            {
                MessageBox.Show(
                    "部分文件无法删除，请先退出正在运行的 VRClocus 后再重试。\n\n"
                    + string.Join("\n", errors.ToArray()),
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            try
            {
                File.Delete(manifestPath);
            }
            catch (Exception ex)
            {
                MessageBox.Show(
                    "无法删除安装记录：\n\n" + ex.Message,
                    "卸载 VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            try
            {
                ShortcutHelper.RemoveInstallShortcuts();
            }
            catch (Exception ex)
            {
                errors.Add("快捷方式：" + ex.Message);
            }

            try
            {
                RegistryHelper.RemoveUninstallEntry();
            }
            catch (Exception ex)
            {
                errors.Add("卸载注册信息：" + ex.Message);
            }

            bool directoryRemoved = false;
            try
            {
                if (Directory.Exists(fullDir))
                {
                    string[] directories = Directory.GetDirectories(
                        fullDir,
                        "*",
                        SearchOption.AllDirectories);
                    Array.Sort(
                        directories,
                        delegate(string left, string right)
                        {
                            return right.Length.CompareTo(left.Length);
                        });
                    foreach (string directory in directories)
                    {
                        if (Directory.GetFileSystemEntries(directory).Length == 0)
                        {
                            Directory.Delete(directory);
                        }
                    }

                    if (Directory.GetFileSystemEntries(fullDir).Length == 0)
                    {
                        Directory.Delete(fullDir);
                        directoryRemoved = true;
                    }
                }
                else
                {
                    directoryRemoved = true;
                }
            }
            catch (Exception ex)
            {
                errors.Add("安装目录：" + ex.Message);
            }

            string message;
            if (errors.Count == 0)
            {
                message = "VRClocus 已卸载。";
                if (!directoryRemoved)
                {
                    message += "\n\n安装目录中还有其他文件，因此保留了该文件夹。";
                }
            }
            else
            {
                message = "卸载完成，但有以下问题：\n\n" + string.Join("\n", errors.ToArray());
            }

            MessageBox.Show(
                message,
                "卸载 VRClocus",
                MessageBoxButtons.OK);
        }

        public static void ScheduleSelfDelete(string executablePath)
        {
            try
            {
                string fullPath = Path.GetFullPath(executablePath);
                string tempRoot = Path.GetTempPath().TrimEnd('\\') + "\\";
                if (!fullPath.StartsWith(tempRoot, StringComparison.OrdinalIgnoreCase))
                {
                    return;
                }

                ProcessStartInfo info = new ProcessStartInfo(
                    "cmd.exe",
                    "/c ping -n 2 127.0.0.1 >nul & del /f /q \"" + fullPath + "\"");
                info.UseShellExecute = false;
                info.CreateNoWindow = true;
                Process.Start(info);
            }
            catch
            {
            }
        }
    }
}
