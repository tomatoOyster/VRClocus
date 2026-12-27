using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Windows.Forms;

namespace VrcClockInstaller
{
    internal static class InstallerProgram
    {
        [STAThread]
        private static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new InstallerForm());
        }
    }

    internal sealed class InstallerForm : Form
    {
        private static readonly Color Accent = Color.FromArgb(79, 70, 229);
        private static readonly Color Ink = Color.FromArgb(24, 32, 51);
        private static readonly Color Muted = Color.FromArgb(102, 112, 133);
        private static readonly Color Border = Color.FromArgb(228, 231, 236);

        private readonly TextBox _pathBox;
        private readonly Button _browseButton;
        private readonly CheckBox _desktopCheck;
        private readonly CheckBox _launchCheck;
        private readonly Label _statusLabel;
        private readonly ProgressBar _progressBar;
        private readonly Button _installButton;
        private readonly Button _cancelButton;

        public InstallerForm()
        {
            Text = "VRClocus 安装程序";
            ClientSize = new Size(620, 400);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowIcon = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.White;
            AutoScaleMode = AutoScaleMode.Dpi;
            AutoScaleDimensions = new SizeF(96F, 96F);
            Font = new Font("Microsoft YaHei UI", 9.5F, FontStyle.Regular, GraphicsUnit.Point);

            Panel header = new Panel();
            header.Dock = DockStyle.Top;
            header.Height = 88;
            header.BackColor = Accent;
            Controls.Add(header);

            Label title = new Label();
            title.Text = "VRClocus";
            title.ForeColor = Color.White;
            title.Font = new Font("Microsoft YaHei UI", 19F, FontStyle.Bold, GraphicsUnit.Point);
            title.AutoSize = true;
            title.Location = new Point(24, 13);
            header.Controls.Add(title);

            Label subtitle = new Label();
            subtitle.Text = "安装程序";
            subtitle.ForeColor = Color.FromArgb(224, 231, 255);
            subtitle.AutoSize = true;
            subtitle.Location = new Point(26, 55);
            header.Controls.Add(subtitle);

            Label version = new Label();
            version.Text = "v" + Product.Version;
            version.ForeColor = Color.White;
            version.AutoSize = true;
            version.Anchor = AnchorStyles.Top | AnchorStyles.Right;
            version.Location = new Point(556, 29);
            header.Controls.Add(version);

            Label locationLabel = new Label();
            locationLabel.Text = "安装位置";
            locationLabel.ForeColor = Ink;
            locationLabel.Font = new Font(Font, FontStyle.Bold);
            locationLabel.AutoSize = true;
            locationLabel.Location = new Point(24, 108);
            Controls.Add(locationLabel);

            string initialDir = RegistryHelper.GetInstalledDir();
            if (string.IsNullOrEmpty(initialDir))
            {
                initialDir = Product.DefaultInstallDir;
            }

            _pathBox = new TextBox();
            _pathBox.Text = initialDir;
            _pathBox.Location = new Point(24, 134);
            _pathBox.Width = 464;
            Controls.Add(_pathBox);

            _browseButton = new Button();
            _browseButton.Text = "浏览...";
            _browseButton.Location = new Point(496, 132);
            _browseButton.Size = new Size(100, 30);
            _browseButton.Click += OnBrowseClick;
            Controls.Add(_browseButton);

            Label hint = new Label();
            hint.Text = "默认安装到 D:\\VRClocus，也可以修改或浏览选择其他文件夹。";
            hint.ForeColor = Muted;
            hint.Font = new Font(Font.FontFamily, 8.5F, FontStyle.Regular, GraphicsUnit.Point);
            hint.AutoSize = true;
            hint.Location = new Point(24, 171);
            Controls.Add(hint);

            _desktopCheck = new CheckBox();
            _desktopCheck.Text = "创建桌面快捷方式";
            _desktopCheck.ForeColor = Ink;
            _desktopCheck.AutoSize = true;
            _desktopCheck.Checked = true;
            _desktopCheck.Location = new Point(24, 202);
            Controls.Add(_desktopCheck);

            _launchCheck = new CheckBox();
            _launchCheck.Text = "安装完成后启动 VRClocus";
            _launchCheck.ForeColor = Ink;
            _launchCheck.AutoSize = true;
            _launchCheck.Checked = true;
            _launchCheck.Location = new Point(24, 230);
            Controls.Add(_launchCheck);

            _statusLabel = new Label();
            _statusLabel.Text = "准备安装";
            _statusLabel.ForeColor = Muted;
            _statusLabel.AutoSize = true;
            _statusLabel.Location = new Point(24, 276);
            Controls.Add(_statusLabel);

            _progressBar = new ProgressBar();
            _progressBar.Location = new Point(24, 302);
            _progressBar.Size = new Size(572, 8);
            _progressBar.Style = ProgressBarStyle.Continuous;
            _progressBar.Visible = false;
            Controls.Add(_progressBar);

            _cancelButton = new Button();
            _cancelButton.Text = "取消";
            _cancelButton.Location = new Point(396, 346);
            _cancelButton.Size = new Size(96, 34);
            _cancelButton.BackColor = Color.White;
            _cancelButton.ForeColor = Ink;
            _cancelButton.FlatStyle = FlatStyle.Flat;
            _cancelButton.FlatAppearance.BorderColor = Border;
            _cancelButton.Click += delegate { Close(); };
            Controls.Add(_cancelButton);

            _installButton = new Button();
            _installButton.Text = "安装";
            _installButton.Location = new Point(500, 346);
            _installButton.Size = new Size(96, 34);
            _installButton.BackColor = Accent;
            _installButton.ForeColor = Color.White;
            _installButton.FlatStyle = FlatStyle.Flat;
            _installButton.FlatAppearance.BorderSize = 0;
            _installButton.Font = new Font(Font, FontStyle.Bold);
            _installButton.Click += OnInstallClick;
            Controls.Add(_installButton);

            AcceptButton = _installButton;
            CancelButton = _cancelButton;
        }

        private void OnBrowseClick(object sender, EventArgs e)
        {
            using (FolderBrowserDialog dialog = new FolderBrowserDialog())
            {
                dialog.Description = "选择 VRClocus的安装位置";
                dialog.ShowNewFolderButton = true;
                string current = _pathBox.Text.Trim().Trim('"');
                if (Directory.Exists(current))
                {
                    dialog.SelectedPath = current;
                }
                else
                {
                    try
                    {
                        string parent = Path.GetDirectoryName(current);
                        if (!string.IsNullOrEmpty(parent) && Directory.Exists(parent))
                        {
                            dialog.SelectedPath = parent;
                        }
                    }
                    catch
                    {
                    }
                }

                if (dialog.ShowDialog(this) == DialogResult.OK)
                {
                    _pathBox.Text = dialog.SelectedPath;
                }
            }
        }

        private void OnInstallClick(object sender, EventArgs e)
        {
            string installDir;
            if (!TryGetInstallDirectory(out installDir))
            {
                return;
            }

            _pathBox.Text = installDir;

            if (Process.GetProcessesByName(
                    Path.GetFileNameWithoutExtension(Product.MainExeName)).Length > 0
                || Process.GetProcessesByName(
                    Path.GetFileNameWithoutExtension(Product.LegacyMainExeName)).Length > 0)
            {
                MessageBox.Show(
                    this,
                    "请先退出正在运行的 VRClocus，再继续安装。",
                    "VRClocus",
                    MessageBoxButtons.OK);
                return;
            }

            SetBusy(true, "正在安装...");
            try
            {
                long installedBytes = ExtractPayload(installDir);
                ShortcutHelper.CreateInstallShortcuts(installDir, _desktopCheck.Checked);
                RegistryHelper.WriteUninstallEntry(installDir, installedBytes);

                _progressBar.Style = ProgressBarStyle.Continuous;
                _progressBar.Value = 100;
                _statusLabel.Text = "安装完成";

                MessageBox.Show(
                    this,
                    "安装完成。\n\n安装位置：" + installDir + "\n已创建开始菜单快捷方式。",
                    "VRClocus",
                    MessageBoxButtons.OK);

                if (_launchCheck.Checked)
                {
                    ShortcutHelper.LaunchApplication(installDir);
                }

                DialogResult = DialogResult.OK;
                Close();
            }
            catch (UnauthorizedAccessException)
            {
                ShowInstallError("没有权限写入所选文件夹。请选择其他位置，例如默认的 D:\\VRClocus。");
                SetBusy(false, "安装未完成");
            }
            catch (IOException ex)
            {
                ShowInstallError(
                    "无法写入安装文件。请先退出正在运行的 VRClocus，然后重试。\n\n" + ex.Message);
                SetBusy(false, "安装未完成");
            }
            catch (Exception ex)
            {
                ShowInstallError("安装失败：\n\n" + ex.Message);
                SetBusy(false, "安装未完成");
            }
        }

        private void ShowInstallError(string message)
        {
            MessageBox.Show(this, message, "VRClocus", MessageBoxButtons.OK);
        }

        private void SetBusy(bool busy, string status)
        {
            _pathBox.Enabled = !busy;
            _browseButton.Enabled = !busy;
            _desktopCheck.Enabled = !busy;
            _launchCheck.Enabled = !busy;
            _installButton.Enabled = !busy;
            _cancelButton.Enabled = !busy;
            _progressBar.Visible = busy;
            _progressBar.Style = busy ? ProgressBarStyle.Marquee : ProgressBarStyle.Continuous;
            _progressBar.MarqueeAnimationSpeed = 30;
            _statusLabel.Text = status;
            Application.DoEvents();
        }

        private bool TryGetInstallDirectory(out string installDir)
        {
            installDir = null;
            string raw = _pathBox.Text.Trim();
            if (raw.Length >= 2 && raw.StartsWith("\"") && raw.EndsWith("\""))
            {
                raw = raw.Substring(1, raw.Length - 2).Trim();
            }

            if (raw.Length == 0)
            {
                ShowInputError("请输入安装位置。");
                return false;
            }

            string full;
            try
            {
                full = Path.GetFullPath(raw);
            }
            catch (Exception ex)
            {
                ShowInputError("安装位置无效：" + ex.Message);
                return false;
            }

            string root = Path.GetPathRoot(full) ?? string.Empty;
            if (string.Equals(
                full.TrimEnd('\\', '/'),
                root.TrimEnd('\\', '/'),
                StringComparison.OrdinalIgnoreCase))
            {
                ShowInputError("不能直接安装到磁盘根目录，请选择或输入一个子文件夹。");
                return false;
            }

            string windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            if (!string.IsNullOrEmpty(windows))
            {
                string windowsRoot = windows.TrimEnd('\\');
                if (string.Equals(full.TrimEnd('\\'), windowsRoot, StringComparison.OrdinalIgnoreCase)
                    || full.StartsWith(windowsRoot + "\\", StringComparison.OrdinalIgnoreCase))
                {
                    ShowInputError("请不要安装到 Windows 系统目录。");
                    return false;
                }
            }

            installDir = full.TrimEnd('\\', '/');
            return true;
        }

        private void ShowInputError(string message)
        {
            MessageBox.Show(this, message, "VRClocus", MessageBoxButtons.OK);
            _pathBox.Focus();
            _pathBox.SelectAll();
        }

        private static long ExtractPayload(string targetDir)
        {
            Directory.CreateDirectory(targetDir);
            string tempZip = Path.Combine(
                Path.GetTempPath(),
                "vrc_clock_payload_" + Guid.NewGuid().ToString("N") + ".zip");
            try
            {
                using (Stream resource = Assembly.GetExecutingAssembly()
                    .GetManifestResourceStream(Product.PayloadResourceName))
                {
                    if (resource == null)
                    {
                        throw new InvalidOperationException("安装程序缺少内嵌数据。");
                    }

                    using (FileStream output = new FileStream(
                        tempZip,
                        FileMode.Create,
                        FileAccess.Write,
                        FileShare.None))
                    {
                        resource.CopyTo(output);
                    }
                }

                string fullTarget = Path.GetFullPath(targetDir).TrimEnd(
                    Path.DirectorySeparatorChar,
                    Path.AltDirectorySeparatorChar);
                string prefix = fullTarget + Path.DirectorySeparatorChar;
                string manifestPath = Path.Combine(fullTarget, Product.ManifestFileName);
                List<string> previousFiles = new List<string>();
                if (File.Exists(manifestPath))
                {
                    try
                    {
                        previousFiles.AddRange(File.ReadAllLines(manifestPath, Encoding.UTF8));
                    }
                    catch
                    {
                    }
                }

                List<string> relativeFiles = new List<string>();
                long totalBytes = 0;

                using (ZipArchive archive = ZipFile.OpenRead(tempZip))
                {
                    foreach (ZipArchiveEntry entry in archive.Entries)
                    {
                        string relative = entry.FullName.Replace('/', '\\');
                        if (relative.EndsWith("\\"))
                        {
                            continue;
                        }

                        string destination = Path.GetFullPath(Path.Combine(fullTarget, relative));
                        if (!destination.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                        {
                            throw new InvalidOperationException("安装包内含有无效的文件路径。");
                        }

                        string parent = Path.GetDirectoryName(destination);
                        if (!string.IsNullOrEmpty(parent) && !Directory.Exists(parent))
                        {
                            Directory.CreateDirectory(parent);
                        }

                        entry.ExtractToFile(destination, true);
                        relativeFiles.Add(relative);
                        totalBytes += entry.Length;
                    }
                }

                HashSet<string> newFiles = new HashSet<string>(
                    relativeFiles,
                    StringComparer.OrdinalIgnoreCase);
                foreach (string rawPrevious in previousFiles)
                {
                    string previous = rawPrevious.Trim();
                    if (previous.Length == 0 || newFiles.Contains(previous))
                    {
                        continue;
                    }

                    string previousPath;
                    try
                    {
                        previousPath = Path.GetFullPath(Path.Combine(fullTarget, previous));
                    }
                    catch
                    {
                        continue;
                    }

                    if (!previousPath.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }

                    if (File.Exists(previousPath))
                    {
                        try
                        {
                            File.Delete(previousPath);
                        }
                        catch
                        {
                        }
                    }
                }

                relativeFiles.Sort(StringComparer.OrdinalIgnoreCase);
                File.WriteAllLines(
                    manifestPath,
                    relativeFiles.ToArray(),
                    new UTF8Encoding(false));
                totalBytes += new FileInfo(manifestPath).Length;
                return totalBytes;
            }
            finally
            {
                try
                {
                    if (File.Exists(tempZip))
                    {
                        File.Delete(tempZip);
                    }
                }
                catch
                {
                }
            }
        }
    }
}
