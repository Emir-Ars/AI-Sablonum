"""Kurulan paketin testleri. surum.json'daki dosyalar geçici bir Git deposuna kopyalanır ve kurulu kontrol.py çalıştırılır.

Gerçek kurucu (kur.ps1) yalnız Windows'ta çalıştığı için onu tests/kur-smoke.ps1 dener; buradakiler Linux'ta da koşar.
"""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PACKAGE = json.loads((REPO / "surum.json").read_text(encoding="utf-8"))
CORE = REPO / "genel" / "KURALLAR.md"
GUIDES = REPO / "sablon" / "docs" / "rehber"
TEST_COMMAND = {"name": "testler", "run": "{python} -m unittest discover -s tests"}
SAMPLE_TEST = "import unittest\n\n\nclass SampleTest(unittest.TestCase):\n    def test_sum(self):\n        self.assertEqual(4, 2 + 2)\n"


def load_kontrol():
    spec = importlib.util.spec_from_file_location("kurulan_kontrol", GUIDES / "kontrol.py")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module  # dataclass, modülü burada arar.
    spec.loader.exec_module(module)
    return module


class InstalledProject(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name).resolve()
        for item in PACKAGE["copyFiles"]:
            target = self.root / item["target"]
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(REPO / item["source"], target)
        self.git("init", "-q", "-b", "main")

    def git(self, *args):
        identity = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false"]
        return subprocess.run(["git", *identity, *args], cwd=self.root, check=True, capture_output=True)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="\n")

    def use_real_command(self):
        config = json.loads((self.root / "kontrol.json").read_text(encoding="utf-8"))
        config["commands"] = [TEST_COMMAND]
        self.write("kontrol.json", json.dumps(config))
        self.write("tests/test_sample.py", SAMPLE_TEST)
        self.write(".gitignore", "__pycache__/\n")

    def kontrol(self, *args):
        env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        done = subprocess.run([sys.executable, "docs/rehber/kontrol.py", *args], cwd=self.root, env=env,
                              capture_output=True, encoding="utf-8")
        return done.returncode, done.stdout + done.stderr

    def test_without_a_command_it_is_not_green(self):
        code, output = self.kontrol()
        self.assertEqual(2, code, output)
        self.assertIn("içinde komut yok", output)

    def test_first_day_is_green_before_and_after_the_first_commit(self):
        self.use_real_command()
        code, output = self.kontrol()
        self.assertEqual(0, code, output)
        self.assertNotIn("BULGU", output)
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "ilk")
        self.git("checkout", "-q", "-b", "is-1")
        self.write("docs/isler/1-ilk.md", (self.root / "docs/rehber/is-sablonu.md").read_text(encoding="utf-8"))
        code, output = self.kontrol()
        self.assertEqual(0, code, output)

    def test_editing_the_installed_script_is_still_reported(self):
        self.use_real_command()
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "ilk")
        self.git("checkout", "-q", "-b", "is-1")
        script = self.root / "docs/rehber/kontrol.py"
        self.write("docs/rehber/kontrol.py", script.read_text(encoding="utf-8") + "\nEXTRA = 1  # noqa\n")
        code, output = self.kontrol()
        self.assertEqual(1, code, output)
        self.assertRegex(output, r"BULGU F-\w+ docs/rehber/kontrol\.py \| kontrol ayarı: .*EXTRA")
        key = "AKIA" + "ABCDEFGHIJKLMNOP"  # Bölünmüş yazılır ki bu depo da gizli bilgi taramasından geçsin.
        self.write("docs/rehber/kontrol.py", script.read_text(encoding="utf-8") + f'KEY = "{key}"\n')
        code, output = self.kontrol()
        self.assertIn("kontrol.py | gizli bilgi", output)

    def test_growing_records_turn_red(self):
        self.use_real_command()
        for path, line in (("docs/DURUM.md", "- satır\n" * 20), ("docs/PROJE.md", "- satır\n" * 100),
                           ("AGENTS.md", "- Uzun bir özel kural.\n" * 400)):
            with self.subTest(path):
                before = (self.root / path).read_text(encoding="utf-8")
                self.write(path, before + line)
                code, output = self.kontrol()
                self.assertEqual(1, code, output)
                self.assertIn(f"SORUN {path}", output)
                self.write(path, before)

    def test_job_file_form_explains_a_finding(self):
        self.use_real_command()
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "ilk")
        self.git("checkout", "-q", "-b", "is-1")
        self.write("src/app.py", "import os  # noqa: F401\n")
        form = (self.root / "docs/rehber/is-sablonu.md").read_text(encoding="utf-8")
        self.write("docs/isler/1-ilk.md", form)
        code, output = self.kontrol()
        self.assertEqual(1, code, output)  # Boş biçimdeki örnek satır açıklama sayılmaz.
        finding = re.search(r"BULGU (F-[0-9a-f]{8}) src/app\.py", output).group(1)
        sample = re.search(r"(?m)^- F-xxxxxxxx: .*$", form).group()
        self.write("docs/isler/1-ilk.md", form.replace("F-xxxxxxxx", finding))
        code, output = self.kontrol()
        self.assertEqual(1, code, output)  # Yalnız numarayı yazıp örnek metni bırakmak da açıklama değildir.
        self.write("docs/isler/1-ilk.md", form.replace(sample, f"- {finding}: Eklenti kaydı bu içe aktarmanın yan etkisine dayanıyor."))
        code, output = self.kontrol()
        self.assertEqual(0, code, output)
        self.assertIn("1 açıklanmış", output)


    def test_delivery_order_keeps_the_result_fresh(self):
        """teslim.md sırası: kayıtlar, kontrol, sonucu iş dosyasına yazma, tek commit. Sonunda yeşil hâlâ geçerli olmalı."""
        self.use_real_command()
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "ilk")
        self.git("checkout", "-q", "-b", "is-1")
        job = (self.root / "docs/rehber/is-sablonu.md").read_text(encoding="utf-8")
        self.write("src/app.py", "x = 1\n")
        self.write("docs/isler/1-ilk.md", job)
        for path in ("docs/DURUM.md", "docs/PROJE.md"):
            self.write(path, (self.root / path).read_text(encoding="utf-8") + "- güncel\n")
        code, output = self.kontrol()
        self.assertEqual(0, code, output)
        self.write("docs/isler/1-ilk.md", job + "\nKontrol yeşil, 1 test geçti.\n")
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "iş ve kayıtları")
        code, output = self.kontrol("--taze-mi")
        self.assertEqual(0, code, output)
        # Ters sıra: kontrolden sonra yazılan durum notu sonucu bayatlatır.
        self.write("docs/DURUM.md", (self.root / "docs/DURUM.md").read_text(encoding="utf-8") + "- sonradan\n")
        code, output = self.kontrol("--taze-mi")
        self.assertEqual(1, code, output)


class GuideTexts(unittest.TestCase):
    def test_delivery_guide_writes_records_before_the_check_and_the_commit(self):
        text = (GUIDES / "teslim.md").read_text(encoding="utf-8")
        headings = re.findall(r"(?m)^## (.+)$", text)
        records, check, commit = (
            next((n for n, title in enumerate(headings) if word in title), -1) for word in ("Kayıt", "Kontrol", "Commit"))
        self.assertNotIn(-1, (records, check, commit), headings)
        self.assertLess(records, check)
        self.assertLess(check, commit)
        body = re.split(r"(?m)^## .+$", text)[1 + records]
        for record in ("İş dosyasında", "docs/DURUM.md", "docs/PROJE.md", "docs/KARARLAR.md"):
            self.assertIn(record, body)

    def test_every_documented_explanation_would_be_accepted(self):
        kontrol = load_kontrol()
        texts = [REPO / "README.md", REPO / "SURUM_NOTLARI.md", CORE, GUIDES / "kontrol.py", *GUIDES.glob("*.md")]
        examples = [line for path in texts for line in re.findall(r"F-[0-9a-f]{8}: [^`\"\n]+", path.read_text(encoding="utf-8"))]
        self.assertGreaterEqual(len(examples), 3)
        self.assertEqual([], [line for line in examples if not kontrol.reason_in(line)])

    def test_installed_sources_are_utf8_without_bom(self):
        for item in PACKAGE["copyFiles"]:
            body = (REPO / item["source"]).read_bytes()
            with self.subTest(item["source"]):
                body.decode("utf-8")
                self.assertFalse(body.startswith(b"\xef\xbb\xbf"))
        self.assertTrue((GUIDES / "kontrol.py").read_bytes().startswith(b"#!/usr/bin/env python3\n"))


class PackageBudget(unittest.TestCase):
    """Her oturumda ve her işte okunan metin sessizce yeniden büyümesin. Sınırı yükseltmek bilinçli bir karar olmalı."""

    def test_core_rules_stay_short(self):
        body = CORE.read_bytes().replace(b"\r\n", b"\n")
        self.assertLessEqual(len(body), 5000)
        self.assertLessEqual(len(body.splitlines()), 60)

    def test_core_leaves_room_for_project_rules(self):
        limit = json.loads((REPO / "sablon/kontrol.json").read_text(encoding="utf-8"))["fileLimits"]["AGENTS.md"]["maxBytes"]
        self.assertLessEqual(len(CORE.read_bytes()) * 2, limit)

    def test_guides_stay_short(self):
        sizes = {path.name: len(path.read_bytes().replace(b"\r\n", b"\n")) for path in GUIDES.glob("*.md")}
        self.assertEqual({}, {name: size for name, size in sizes.items() if size > 3200})
        self.assertLessEqual(sum(sizes.values()), 10000)

    def test_every_guide_is_installed_and_named_by_the_rules(self):
        installed = {item["source"] for item in PACKAGE["copyFiles"]}
        texts = CORE.read_text(encoding="utf-8") + (GUIDES / "planla.md").read_text(encoding="utf-8")
        for path in GUIDES.iterdir():
            if path.is_file():
                self.assertIn(path.relative_to(REPO).as_posix(), installed)
                self.assertIn(f"docs/rehber/{path.name}", texts)


if __name__ == "__main__":
    unittest.main()
