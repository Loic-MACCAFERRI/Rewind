// Rewind Runner debug launcher.
//
// A small Windows program that keeps a copy of the game up to date with the
// GitHub repository and starts it. Copy RewindLauncher.exe to any Windows PC
// and run it: nothing else needs installing.
//
// What it does, in order:
//   1. Asks GitHub which commit "main" is at now. (It reads git's own
//      "info/refs" page, the one `git clone` reads: unlike GitHub's API, it
//      has no limit of 60 requests an hour.)
//   2. If that's not the commit it has, downloads the repository as a zip and
//      swaps it in. Godot's cache (.godot) is kept, so re-importing is quick.
//   3. Makes sure the right Godot editor is there (the version is read from
//      launcher/godot_version.txt in the repository), downloading the official
//      build from Godot's GitHub releases the first time.
//   4. Lets Godot import the files (textures, models...) after each update.
//   5. Play starts the game from its source files, like pressing F5 in the
//      editor: a debug build, so the debug tools (F3 save editor) work.
//
// Everything lives in %LOCALAPPDATA%\RewindLauncher (or the folder given with
// --dir <folder>; --lang fr or --lang en picks the language). Your saves
// don't: Godot keeps them in
// %APPDATA%\Godot\app_userdata\Rewind Runner, so updates never touch them.
//
// It speaks English, or French on a computer set to French (T() below).
// When something goes wrong it says what in plain words (Explain()), and
// offers the website's direct download (the whole game as a zip), which
// works even when an antivirus or a network blocks the launcher.
//
// Written for the C# compiler that comes with Windows (.NET Framework 4,
// C# 5), so it builds with no extra tools: see build.bat.

using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

[assembly: System.Reflection.AssemblyTitle("Rewind Runner launcher")]
[assembly: System.Reflection.AssemblyVersion("1.0.0.0")]

namespace RewindLauncher
{
    static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            // GitHub only accepts modern TLS; old .NET doesn't use it by default.
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "RewindLauncher");
            for (int i = 0; i + 1 < args.Length; i++)
            {
                if (args[i] == "--dir")
                    dir = Path.GetFullPath(args[i + 1]);
                if (args[i] == "--lang")        // "--lang fr" or "--lang en", to override Windows' language
                    Thread.CurrentThread.CurrentUICulture = new CultureInfo(args[i + 1]);
            }
            Application.Run(new LauncherForm(dir));
        }
    }

    class LauncherForm : Form
    {
        const string RepoOwner = "Loic-MACCAFERRI";
        const string Repo = "Rewind";
        const string Branch = "main";
        const string DefaultGodot = "4.7.2-stable";   // if the repository doesn't say
        const string Website = "https://loic-maccaferri.github.io/Rewind/";

        // French if Windows is set to French, English otherwise.
        static readonly bool French = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "fr";
        static string T(string english, string french) { return French ? french : english; }

        // The same colours as the game's menus.
        static readonly Color Bg = ColorTranslator.FromHtml("#070b16");
        static readonly Color Panel = ColorTranslator.FromHtml("#18223d");
        static readonly Color Accent = ColorTranslator.FromHtml("#5cc8ff");
        static readonly Color OnAccent = ColorTranslator.FromHtml("#06101f");
        static readonly Color TextColor = ColorTranslator.FromHtml("#e8edf6");
        static readonly Color Muted = ColorTranslator.FromHtml("#a5b3d0");
        static readonly Color Danger = ColorTranslator.FromHtml("#ff7a6e");

        readonly string _root;       // the launcher's folder
        readonly string _game;       // the game's files
        Label _status;
        Label _version;
        LinkLabel _help;             // "download the whole game from the website", shown after an error
        ProgressBar _bar;
        TextBox _log;
        Button _play, _debug, _editor, _update, _folder;
        bool _busy;

        public LauncherForm(string root)
        {
            _root = root;
            _game = Path.Combine(root, "game");
            Text = "Rewind Runner launcher";
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }
            ClientSize = new Size(640, 420);
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Bg;
            ForeColor = TextColor;
            Font = new Font("Segoe UI", 10f);

            var title = new Label { Text = "REWIND RUNNER", Font = new Font("Segoe UI", 22f, FontStyle.Bold),
                AutoSize = true, Location = new Point(24, 20), ForeColor = TextColor };
            var caption = new Label { Text = T("Debug launcher", "Lanceur de débogage") + "  ·  " + T("updates from", "mises à jour depuis") + " github.com/" + RepoOwner + "/" + Repo,
                AutoSize = true, Location = new Point(27, 62), ForeColor = Muted };
            // Two lines of room: error explanations are longer than "Ready."
            _status = new Label { Text = T("Starting…", "Démarrage…"), AutoSize = false, Location = new Point(27, 92),
                Size = new Size(586, 42), ForeColor = TextColor };
            _bar = new ProgressBar { Location = new Point(27, 138), Size = new Size(586, 8), Style = ProgressBarStyle.Continuous };
            _version = new Label { Text = "", AutoSize = false, Location = new Point(27, 152), Size = new Size(586, 20), ForeColor = Muted };

            // The help link takes the version line's place when something goes wrong.
            _help = new LinkLabel { Text = T("Still stuck? Download the whole game from the website", "Toujours bloqué ? Télécharge le jeu complet depuis le site"),
                AutoSize = true, Location = new Point(27, 152), Visible = false,
                LinkColor = Accent, ActiveLinkColor = TextColor, VisitedLinkColor = Accent };
            _help.LinkClicked += delegate { OpenSite(); };

            _play = MakeButton(T("Play", "Jouer"), 27, 182, 286, true);
            _debug = MakeButton(T("Play with debug console", "Jouer avec la console"), 327, 182, 286, false);
            _editor = MakeButton(T("Open in Godot editor", "Ouvrir dans Godot"), 27, 230, 186, false);
            _update = MakeButton(T("Check for updates", "Mises à jour"), 227, 230, 186, false);
            _folder = MakeButton(T("Open game folder", "Dossier du jeu"), 427, 230, 186, false);
            _play.Click += delegate { Launch(false, false); };
            _debug.Click += delegate { Launch(true, false); };
            _editor.Click += delegate { Launch(false, true); };
            _update.Click += delegate { StartUpdate(); };
            _folder.Click += delegate { if (Directory.Exists(_game)) Process.Start("explorer.exe", "\"" + _game + "\""); };

            _log = new TextBox { Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical,
                Location = new Point(27, 282), Size = new Size(586, 116), BackColor = Panel, ForeColor = Muted,
                BorderStyle = BorderStyle.None, Font = new Font("Consolas", 9f) };

            Controls.AddRange(new Control[] { title, caption, _status, _bar, _version, _help, _play, _debug, _editor, _update, _folder, _log });
            AcceptButton = _play;
            // The buttons stay off until the first check is done (StartUpdate
            // turns "busy" on itself: setting it here would stop it starting).
            _play.Enabled = _debug.Enabled = _editor.Enabled = _update.Enabled = false;
            Shown += delegate { StartUpdate(); };
        }

        Button MakeButton(string text, int x, int y, int w, bool main)
        {
            var b = new Button { Text = text, Location = new Point(x, y), Size = new Size(w, 40), FlatStyle = FlatStyle.Flat,
                BackColor = main ? Accent : Panel, ForeColor = main ? OnAccent : TextColor, Cursor = Cursors.Hand };
            b.FlatAppearance.BorderSize = 0;
            if (main)
            {
                b.Font = new Font("Segoe UI", 11f, FontStyle.Bold);
                // Switched off, it goes grey like the others: a bright button
                // that does nothing looks broken.
                b.EnabledChanged += delegate { b.BackColor = b.Enabled ? Accent : Panel; };
            }
            return b;
        }

        // ------------------------------------------------------------ updating

        void StartUpdate()
        {
            if (_busy) return;
            SetBusy(true);
            _help.Visible = false;
            _version.Visible = true;
            var t = new Thread(UpdateAll);
            t.IsBackground = true;
            t.Start();
        }

        // Runs on its own thread (so the window stays responsive); talks to the
        // window only through Ui().
        void UpdateAll()
        {
            try
            {
                Directory.CreateDirectory(_root);
                string have = ReadText(Path.Combine(_game, ".launcher_commit"));
                string latest = null;
                Status(T("Checking for updates…", "Recherche de mises à jour…"));
                Exception offline = null;
                try { latest = LatestCommit(); }
                catch (Exception e) { offline = e; Log("GitHub: " + e.Message); }

                if (latest == null)
                {
                    // Nothing to play yet: the reason the check failed is the error.
                    if (have == null) throw offline;
                    Status(T("Offline: you can play the version you have.", "Hors ligne : tu peux jouer à la version que tu as."));
                }
                else if (latest != have)
                {
                    Log(have == null ? T("First run: downloading the game.", "Premier lancement : téléchargement du jeu.")
                        : T("New version ", "Nouvelle version ") + Short(latest) + T(" (you had ", " (tu avais ") + Short(have) + ").");
                    DownloadGame(latest);
                    have = latest;
                }
                else Log(T("Up to date (", "À jour (") + Short(have) + ").");

                string godotVersion = ReadText(Path.Combine(_game, "launcher", "godot_version.txt")) ?? DefaultGodot;
                EnsureGodot(godotVersion);

                if (!File.Exists(Path.Combine(_game, ".godot", ".launcher_imported")) ||
                    ReadText(Path.Combine(_game, ".godot", ".launcher_imported")) != have)
                {
                    Status(T("Preparing the game's files (the first time takes a minute or two)…",
                        "Préparation des fichiers du jeu (la première fois prend une minute ou deux)…"));
                    Import(godotVersion);
                    File.WriteAllText(Path.Combine(_game, ".godot", ".launcher_imported"), have);
                }

                string when = File.GetLastWriteTime(Path.Combine(_game, ".launcher_commit")).ToString("d MMM yyyy, HH:mm", French ? CultureInfo.GetCultureInfo("fr-FR") : CultureInfo.InvariantCulture);
                // The game's version number (application/config/version in
                // project.godot), then the exact commit.
                string number = GameVersion();
                string version = (number != null ? "v" + number + " (" + Short(have) + ")" : Short(have));
                Ui(delegate { _version.Text = "Version " + version + "  ·  " + T("downloaded ", "téléchargée le ") + when + "  ·  Godot " + godotVersion; });
                if (latest != null) Status(T("Ready.", "Prêt."));
                Progress(100);
                Ui(delegate { SetBusy(false); });
            }
            catch (Exception e)
            {
                // The plain explanation on screen; the raw message in the log
                // below it, for whoever helps you.
                Log(T("Error: ", "Erreur : ") + e.GetType().Name + ": " + e.Message);
                string explained = Explain(e);
                Ui(delegate
                {
                    _status.ForeColor = Danger;
                    _status.Text = explained;
                    _version.Visible = false;
                    _help.Visible = true;
                    SetBusy(false);
                    bool ready = File.Exists(Path.Combine(_game, "project.godot"));
                    _play.Enabled = _debug.Enabled = _editor.Enabled = ready;
                });
            }
        }

        // The commit the branch is at: from git's "info/refs" page, which lists
        // every branch as "<40-character commit id> refs/heads/<name>".
        string LatestCommit()
        {
            string url = "https://github.com/" + RepoOwner + "/" + Repo + ".git/info/refs?service=git-upload-pack";
            string page;
            using (var web = NewClient()) page = web.DownloadString(url);
            var m = Regex.Match(page, "([0-9a-f]{40}) refs/heads/" + Regex.Escape(Branch) + "\\b");
            if (!m.Success) throw new Exception(T("The game wasn't found on GitHub (branch \"", "Le jeu est introuvable sur GitHub (branche \"") + Branch + "\").");
            return m.Groups[1].Value;
        }

        // Download the repository at `commit` and put it in place of the old
        // copy. It's unpacked next to it first, so a failed download never
        // leaves you with half a game.
        void DownloadGame(string commit)
        {
            string zip = Path.Combine(_root, "game.zip");
            string fresh = Path.Combine(_root, "game_new");
            Status(T("Downloading the game…", "Téléchargement du jeu…"));
            Download("https://codeload.github.com/" + RepoOwner + "/" + Repo + "/zip/" + commit, zip);
            Status(T("Unpacking…", "Décompression…"));
            if (Directory.Exists(fresh)) Directory.Delete(fresh, true);
            ZipFile.ExtractToDirectory(zip, fresh);
            File.Delete(zip);
            // The zip holds one folder ("Rewind-<commit>"): that's the game.
            string[] inside = Directory.GetDirectories(fresh);
            if (inside.Length != 1 || !File.Exists(Path.Combine(inside[0], "project.godot")))
                throw new Exception(T("The download doesn't look like the game (no project.godot).", "Le fichier téléchargé ne ressemble pas au jeu (pas de project.godot)."));
            // Keep Godot's cache: only what changed gets imported again.
            string oldCache = Path.Combine(_game, ".godot");
            if (Directory.Exists(oldCache)) Directory.Move(oldCache, Path.Combine(inside[0], ".godot"));
            if (Directory.Exists(_game)) Directory.Delete(_game, true);
            Directory.Move(inside[0], _game);
            Directory.Delete(fresh, true);
            File.WriteAllText(Path.Combine(_game, ".launcher_commit"), commit);
            Log(T("Installed ", "Installé : ") + Short(commit) + ".");
        }

        // The official Godot build, from Godot's own GitHub releases.
        void EnsureGodot(string version)
        {
            string folder = Path.Combine(_root, "godot", version);
            if (File.Exists(GodotExe(version, true)) && File.Exists(GodotExe(version, false))) return;
            Log(T("Downloading Godot ", "Téléchargement de Godot ") + version + T(" (about 70 MB, once).", " (environ 70 Mo, une seule fois)."));
            Status(T("Downloading Godot ", "Téléchargement de Godot ") + version + "…");
            string zip = Path.Combine(_root, "godot.zip");
            Download("https://github.com/godotengine/godot/releases/download/" + version + "/Godot_v" + version + "_win64.exe.zip", zip);
            if (Directory.Exists(folder)) Directory.Delete(folder, true);
            ZipFile.ExtractToDirectory(zip, folder);
            File.Delete(zip);
            if (!File.Exists(GodotExe(version, false)))
                throw new Exception(T("Godot's download didn't contain Godot_v", "Le téléchargement de Godot ne contenait pas Godot_v") + version + "_win64.exe.");
            Log("Godot " + version + T(" is ready.", " est prêt."));
        }

        string GodotExe(string version, bool console)
        {
            return Path.Combine(_root, "godot", version, "Godot_v" + version + "_win64" + (console ? "_console" : "") + ".exe");
        }

        // Godot converts the textures, models and sounds into its own format
        // (the .godot folder) before the game can run from its source files.
        void Import(string version)
        {
            Log(T("Importing files…", "Import des fichiers…"));
            var info = new ProcessStartInfo(GodotExe(version, true), "--headless --path \"" + _game + "\" --import")
            {
                UseShellExecute = false, CreateNoWindow = true,
                RedirectStandardOutput = true, RedirectStandardError = true,
            };
            using (var p = Process.Start(info))
            {
                p.OutputDataReceived += delegate { };
                p.ErrorDataReceived += delegate { };
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(15 * 60 * 1000))
                {
                    try { p.Kill(); } catch { }
                    throw new Exception(T("Preparing the game's files took too long. Try again.", "La préparation des fichiers a pris trop de temps. Réessaie."));
                }
            }
            Directory.CreateDirectory(Path.Combine(_game, ".godot"));
            Log(T("Files imported.", "Fichiers importés."));
        }

        void Download(string url, string file)
        {
            var request = (HttpWebRequest)WebRequest.Create(url);
            request.UserAgent = "RewindLauncher";
            using (var response = (HttpWebResponse)request.GetResponse())
            using (var input = response.GetResponseStream())
            using (var output = File.Create(file))
            {
                long total = response.ContentLength;
                var buffer = new byte[81920];
                long done = 0;
                int read;
                int lastPercent = -1;
                while ((read = input.Read(buffer, 0, buffer.Length)) > 0)
                {
                    output.Write(buffer, 0, read);
                    done += read;
                    int percent = total > 0 ? (int)(done * 100 / total) : (int)(done / (1024 * 1024)) % 100;
                    if (percent != lastPercent) { lastPercent = percent; Progress(percent); }
                }
            }
        }

        static WebClient NewClient()
        {
            var web = new WebClient();
            web.Headers[HttpRequestHeader.UserAgent] = "RewindLauncher";
            return web;
        }

        // ------------------------------------------------------------ starting

        void Launch(bool console, bool editor)
        {
            string version = ReadText(Path.Combine(_game, "launcher", "godot_version.txt")) ?? DefaultGodot;
            string exe = GodotExe(version, console);
            if (!File.Exists(exe) || !File.Exists(Path.Combine(_game, "project.godot")))
            {
                Status(T("The game isn't ready yet.", "Le jeu n'est pas encore prêt."));
                return;
            }
            string args = (editor ? "--editor " : "") + "--path \"" + _game + "\"";
            var info = new ProcessStartInfo(exe, args) { UseShellExecute = false, WorkingDirectory = _game };
            Process.Start(info);
            Log(editor ? T("Opened the editor.", "Éditeur ouvert.") : console ? T("Started with the debug console.", "Lancé avec la console.") : T("Started the game.", "Jeu lancé."));
            if (!console && !editor) WindowState = FormWindowState.Minimized;
        }

        // ------------------------------------------------------------ errors

        // What went wrong, in words a player can act on. Windows' own messages
        // ("The remote name could not be resolved: 'codeload.github.com'") are
        // accurate but don't say what to do; they still go in the log.
        static string Explain(Exception e)
        {
            var web = e as WebException;
            if (web != null)
            {
                switch (web.Status)
                {
                    case WebExceptionStatus.NameResolutionFailure:
                    case WebExceptionStatus.ConnectFailure:
                    case WebExceptionStatus.Timeout:
                    case WebExceptionStatus.ProxyNameResolutionFailure:
                        return T("Can't reach GitHub. Check your internet connection, or try another network (some school and work networks block it).",
                                 "Impossible de joindre GitHub. Vérifie ta connexion Internet, ou essaie un autre réseau (certains réseaux d'école ou de travail le bloquent).");
                    case WebExceptionStatus.TrustFailure:
                    case WebExceptionStatus.SecureChannelFailure:
                        return T("The secure connection to GitHub failed. An antivirus or a proxy may be filtering it.",
                                 "La connexion sécurisée à GitHub a échoué. Un antivirus ou un proxy la filtre peut-être.");
                    case WebExceptionStatus.ProtocolError:
                        var response = web.Response as HttpWebResponse;
                        int code = response != null ? (int)response.StatusCode : 0;
                        if (code == 403 || code == 429)
                            return T("GitHub is limiting downloads right now. Wait a few minutes, then press Check for updates.",
                                     "GitHub limite les téléchargements pour l'instant. Attends quelques minutes, puis appuie sur Mises à jour.");
                        return T("GitHub answered with an error (", "GitHub a répondu par une erreur (") + code + T("). Try again in a moment.", "). Réessaie dans un moment.");
                    default:
                        return T("The download was interrupted. Press Check for updates to try again.",
                                 "Le téléchargement a été interrompu. Appuie sur Mises à jour pour réessayer.");
                }
            }
            if (e is UnauthorizedAccessException)
                return T("Windows refused to let the launcher write its files. An antivirus may be blocking it.",
                         "Windows a empêché le lanceur d'écrire ses fichiers. Un antivirus le bloque peut-être.");
            if (e is IOException)
            {
                // 0x70 / 0x27: the disk is full.
                int hr = System.Runtime.InteropServices.Marshal.GetHRForException(e) & 0xFFFF;
                if (hr == 0x70 || hr == 0x27)
                    return T("The disk is full. Free some space (the game needs about 300 MB), then try again.",
                             "Le disque est plein. Libère de la place (le jeu a besoin d'environ 300 Mo), puis réessaie.");
                return T("A file couldn't be written. Close the game if it's open (or an antivirus may be blocking it), then try again.",
                         "Un fichier n'a pas pu être écrit. Ferme le jeu s'il est ouvert (ou un antivirus le bloque peut-être), puis réessaie.");
            }
            if (e is InvalidDataException)
                return T("The download was damaged. Press Check for updates to try again.",
                         "Le fichier téléchargé est abîmé. Appuie sur Mises à jour pour réessayer.");
            return e.Message;
        }

        // The website, in French for French players.
        static void OpenSite()
        {
            try { Process.Start(Website + (French ? "fr.html" : "")); } catch { }
        }

        // The number in project.godot (application/config/version="0.2").
        string GameVersion()
        {
            string file = Path.Combine(_game, "project.godot");
            if (!File.Exists(file)) return null;
            var m = Regex.Match(File.ReadAllText(file), "^config/version=\"([^\"]*)\"", RegexOptions.Multiline);
            return m.Success && m.Groups[1].Value != "" ? m.Groups[1].Value : null;
        }

        // ------------------------------------------------------------ helpers

        void SetBusy(bool busy)
        {
            _busy = busy;
            _play.Enabled = _debug.Enabled = _editor.Enabled = _update.Enabled = !busy;
            _bar.Visible = busy;
            if (!busy) _status.ForeColor = _status.ForeColor == Danger ? Danger : TextColor;
        }

        void Status(string text) { Ui(delegate { _status.ForeColor = TextColor; _status.Text = text; }); Log(text); }
        void Progress(int percent) { Ui(delegate { _bar.Value = Math.Max(0, Math.Min(100, percent)); }); }

        void Log(string text)
        {
            string line = DateTime.Now.ToString("HH:mm:ss") + "  " + text + Environment.NewLine;
            Ui(delegate { _log.AppendText(line); });
        }

        void Ui(MethodInvoker action)
        {
            if (IsDisposed) return;
            if (InvokeRequired) { try { BeginInvoke(action); } catch (InvalidOperationException) { } }
            else action();
        }

        static string ReadText(string file)
        {
            return File.Exists(file) ? File.ReadAllText(file).Trim() : null;
        }

        static string Short(string commit)
        {
            return commit == null ? "none" : commit.Substring(0, Math.Min(7, commit.Length));
        }
    }
}
