"""sablon/docs/rehber/kontrol.py testleri. Her test gerçek bir geçici Git deposunda betiği baştan sona çalıştırır.

Çalıştırma: python -m unittest discover -s tests -p "test_*.py"
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SCRIPT = REPO / "sablon" / "docs" / "rehber" / "kontrol.py"
GIT_ENV = {
    **{key: value for key, value in os.environ.items() if not key.startswith("GIT_")},
    "GIT_CONFIG_GLOBAL": os.devnull,
    "GIT_CONFIG_NOSYSTEM": "1",
}
PASSING = "print('Ran 3 tests in 0.1s')\n"
PY_TESTS = """import unittest


class Toplama(unittest.TestCase):
    def test_iki_sayi(self):
        self.assertEqual(1 + 1, 2)
        self.assertEqual(2 + 2, 4)

    def test_negatif(self):
        self.assertEqual(-1 + 1, 0)
"""


class Project(unittest.TestCase):
    """Tabanı main dalında commit edilmiş küçük bir proje; test, çalışma klasörünü değiştirip betiği çalıştırır."""

    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="kontrol test ")).resolve()  # Boşluklu yol bilerek.
        self.addCleanup(self.remove)
        self.git("init", "-q", "-b", "main")
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}])
        self.write("kos.py", PASSING)
        self.write("app.py", "def topla(a, b):\n    return a + b\n")
        self.write("tests/test_app.py", PY_TESTS)
        self.commit("taban")

    def remove(self):
        for path in (self.root / ".git").rglob("*"):
            path.chmod(0o700)  # Windows, salt okunur Git nesnelerini silmez.
        shutil.rmtree(self.root, ignore_errors=True)

    def git(self, *args, cwd=None):
        identity = ["-c", "user.name=deneme", "-c", "user.email=deneme@example.invalid", "-c", "commit.gpgsign=false"]
        done = subprocess.run(["git", *identity, *args], cwd=cwd or self.root, env=GIT_ENV, capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout.strip()

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", message)

    def configure(self, **fields):
        self.write("kontrol.json", json.dumps(fields, ensure_ascii=False))

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(text.encode("utf-8"))

    def kontrol(self, *args, script=SCRIPT, cwd=None, typed=b""):
        done = subprocess.run([sys.executable, str(script), *args], cwd=cwd or self.root, env=GIT_ENV, input=typed, capture_output=True)
        self.assertEqual(done.stderr.decode("utf-8", "replace"), "")
        return done.returncode, done.stdout.decode("utf-8")

    def expect(self, code, *parts, args=(), **options):
        got, out = self.kontrol(*args, **options)
        self.assertEqual(got, code, out)
        for part in parts:
            self.assertIn(part, out)
        return out

    def expect_finding(self, kind, *parts):
        out = self.expect(1, *parts, args=["--fark"])
        self.assertRegex(out, rf"(?m)^BULGU F-[0-9a-f]{{8}} .*\| {kind}: ")
        return out

    def expect_each(self, kind, cases):
        """Her örnek satırı ayrı dosyaya koyar; tek taramada hepsinin ayrı ayrı bulunmasını bekler."""
        samples = {f"ornek{number}/{path}": line for number, (path, line) in enumerate((p, x) for p, lines in cases.items() for x in lines)}
        for path, line in samples.items():
            self.write(path, line + "\n")
        out = self.expect(1, args=["--fark"])
        for path, line in samples.items():
            with self.subTest(line):
                self.assertRegex(out, rf"(?m)^BULGU F-[0-9a-f]{{8}} {re.escape(path)} \| {kind}: ")

    def expect_clean(self):
        return self.expect(0, "0 açık", args=["--fark"])

    def record(self):
        return json.loads((self.root / ".git/kontrol/son.json").read_text(encoding="utf-8"))


class Settings(Project):
    def test_missing_settings_are_not_green(self):
        (self.root / "kontrol.json").unlink()
        self.expect(2, "YAPILAMADI", "kontrol.json bulunamadı")

    def test_sample_settings_ask_for_the_real_command(self):
        shutil.copy(REPO / "sablon" / "kontrol.json", self.root / "kontrol.json")
        self.expect(2, "komut yok", "kullanıcıya sor")

    def test_broken_settings_are_refused(self):
        good = {"name": "testler", "run": "x"}
        cases = {
            "okunamadı": "{",
            "nesne olmalı": "[]",
            "bilinmeyen alan: comands": '{"comands": []}',
            "commands alanının türü yanlış": '{"commands": "pytest"}',
            "longFileLines alanının türü yanlış": '{"longFileLines": true}',
            "name ve run olmalı": json.dumps({"commands": [{"name": "testler"}]}),
            "başka yalnız runWindows": json.dumps({"commands": [{**good, "allowFailure": True}]}),
            "run alanı boş olmayan": json.dumps({"commands": [{"name": "testler", "run": " "}]}),
            "evidenceIgnore yalnız metinlerden": '{"evidenceIgnore": [1]}',
            "timeoutSeconds alanı pozitif": json.dumps({"commands": [{**good, "timeoutSeconds": 0}]}),
            "fileLimits/AGENTS.md": json.dumps({"commands": [good], "fileLimits": {"AGENTS.md": {"max": 5}}}),
        }
        for message, text in cases.items():
            with self.subTest(message):
                self.write("kontrol.json", text)
                self.expect(2, "YAPILAMADI", message)

    def test_commands_that_hide_failure_are_refused(self):
        for run in ("pytest || true", "pytest; echo tamam", "pytest | tail -5", "pytest & exit 0", "ruff check --exit-zero", "jest --passWithNoTests"):
            with self.subTest(run):
                self.configure(commands=[{"name": "testler", "run": run}])
                self.expect(2, "başarısızlığı gizleyebilir")
        self.configure(commands=[{"name": "testler", "run": '{python} -c "import os; print(1 | 2)" && {python} kos.py 2>&1'}])
        self.commit("tırnak içindeki işaretler komutu bölmez")
        self.expect(0)

    def test_line_breaks_in_a_command_are_refused(self):
        for key in ("run", "runWindows"):
            for ending in ("\n", "\r", "\r\n"):
                with self.subTest(key=key, ending=ending):
                    self.configure(commands=[{"name": "testler", "run": "pytest", key: f"pytest{ending}true"}])
                    self.expect(2, "satır sonu", "başarısızlığı gizleyebilir")

    def test_failure_hidden_inside_a_subshell_or_quotes_is_refused(self):
        cases = {
            "run": ['sh -c "pytest || true"', "bash -lc 'pytest; true'", '/bin/bash -o pipefail -c "pytest | tail -5"', 'docker compose exec web sh -c "pytest & wait"',
                    'sh -c "ruff check --exit-zero"', 'cmd /c "pytest & exit 0"', 'cmd.exe /s /c"pytest || ver"', 'powershell -c "pytest; exit 0"',
                    'pwsh -NoProfile -Command "pytest; exit 0"', 'powershell "pytest; exit 0"', 'ruff check "--exit-zero"', 'pytest \\" || true \\"'],
            "runWindows": ["pytest 'a & exit 0 & rem '"],  # cmd.exe tek tırnağı tırnak saymaz.
        }
        for key, lines in cases.items():
            for line in lines:
                with self.subTest(line):
                    self.configure(commands=[{"name": "testler", "run": "pytest", key: line}])
                    self.expect(2, "başarısızlığı gizleyebilir")

    def test_harmless_quotes_and_subshells_are_accepted(self):
        lines = ['{python} -c "import os; print(1 | 2)"', 'sh -c "cd web && npm test"', 'powershell -File test.ps1 -Filter "a|b"', 'pytest tests/sh -k "a|b"']
        for line in lines:
            with self.subTest(line):
                self.configure(commands=[{"name": "testler", "run": line}])
                self.expect(1, "kontrol ayarı", args=["--fark"])  # Komut kabul edildi, yalnız ayar değişikliği bulundu.

    def test_settings_are_found_from_a_subfolder(self):
        self.expect(0, "YEŞİL", cwd=self.root / "tests")

    def test_folder_without_git_is_not_green(self):
        with tempfile.TemporaryDirectory() as folder:
            shutil.copy(self.root / "kontrol.json", folder)
            self.expect(2, "YAPILAMADI", cwd=folder)


class Commands(Project):
    def test_green_run_leaves_a_record(self):
        out = self.expect(0, "GEÇTİ testler", "Ran 3 tests", "SONUÇ: YEŞİL | 1/1 komut geçti")
        self.assertLessEqual(len(out.splitlines()), 5)
        record = self.record()
        self.assertEqual((record["result"], record["commit"]), ("green", self.git("rev-parse", "HEAD")))
        self.assertEqual(record["commands"][0]["exitCode"], 0)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_failure_is_red_and_short_but_fully_logged(self):
        self.write("kos.py", "for n in range(5000):\n    print('line', n)\nraise SystemExit(3)\n")
        out = self.expect(1, "KALDI testler", "çıkış kodu 3", "line 4999", "SONUÇ: KIRMIZI | 0/1")
        self.assertLessEqual(len(out.splitlines()), 30)
        log = self.root / self.record()["commands"][0]["log"]
        self.assertEqual(len(log.read_text(encoding="utf-8").splitlines()), 5000)

    def test_every_command_runs_even_after_a_failure(self):
        self.write("kir.py", "raise SystemExit(1)\n")
        self.configure(commands=[{"name": "önce", "run": "{python} kir.py"}, {"name": "sonra", "run": "{python} kos.py"}])
        self.expect(1, "KALDI önce", "GEÇTİ sonra", "1/2 komut geçti")

    def test_a_run_without_tests_is_red(self):
        for text in ("Ran 0 tests in 0.0s", "collected 0 items", "No tests found, exiting with code 0", "===== no tests ran in 0.01s ====="):
            with self.subTest(text):
                self.write("kos.py", f"print({text!r})\n")
                self.expect(1, "hiç test koşmadı")

    def test_empty_runs_of_other_test_tools_are_red(self):
        empty = {
            "cargo": "running 0 tests\n\ntest result: ok. 0 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s",
            "go, test dosyası yok": "?   \texample.com/a\t[no test files]",
            "go, süzgeç boş": "testing: warning: no tests to run\nPASS\nok  \texample.com/a\t0.002s [no tests to run]",
            "pester": "Tests completed in 57ms\nTests Passed: 0, Failed: 0, Skipped: 0 NotRun: 0",
            "vitest": "No test files found, exiting with code 0",
        }
        for tool, text in empty.items():
            with self.subTest(tool):
                self.write("kos.py", f"print({text!r})\n")
                self.expect(1, "hiç test koşmadı")

    def test_empty_parts_of_a_real_run_are_fine(self):
        real = {
            "cargo": "test result: ok. 12 passed; 0 failed; 0 ignored\n" + "x" * 70_000 + "\n   Doc-tests a\ntest result: ok. 0 passed; 0 failed; 0 ignored",
            "go": "?   \texample.com/a\t[no test files]\nok  \texample.com/b\t0.013s\nok  \texample.com/c\t0.002s [no tests to run]",
            "go, önbellek": "?   \texample.com/a\t[no test files]\nok  \texample.com/b\t(cached)",
            "pester": "Tests Passed: 0, Failed: 0, Skipped: 0 NotRun: 0\nTests Passed: 10, Failed: 0, Skipped: 0 NotRun: 0",
            "unittest": "Ran 0 tests in 0.0s\nRan 10 tests in 0.1s",
        }
        for tool, text in real.items():
            with self.subTest(tool):
                self.write("kos.py", f"print({text!r})\n")
                out = self.expect(0, "GEÇTİ testler")
                self.assertNotRegex(out, r"GEÇTİ .* (?:0 passed|Ran 0)")

    def test_timeout_stops_the_whole_process_tree(self):
        self.write("cocuk.py", "import time, pathlib\ntime.sleep(4)\npathlib.Path('yasiyor.txt').write_text('x')\n")
        self.write("kos.py", "import subprocess, sys\nsubprocess.run([sys.executable, 'cocuk.py'])\n")
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py", "timeoutSeconds": 1}])
        self.expect(1, "1 saniyede bitmedi")
        time.sleep(4)
        self.assertFalse((self.root / "yasiyor.txt").exists())

    def test_commands_cannot_wait_for_the_keyboard(self):
        self.write("kos.py", "import sys\nprint('1 passed', repr(sys.stdin.read()))\n")
        self.expect(0, "1 passed ''", typed=b"evet")

    def test_code_changed_during_the_run_is_red(self):
        self.write("kos.py", "open('app.py', 'a').write('# ek\\n')\n")
        self.expect(1, "Kontrol sürerken dosya değişti: app.py")
        self.write("kos.py", "open('rapor.xml', 'w').write('x')\n")
        self.expect(1, "Kontrol sürerken dosya değişti: rapor.xml", ".gitignore")

    def test_file_limits(self):
        self.write("AGENTS.md", "kural\n" * 10)
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}], fileLimits={"AGENTS.md": {"maxLines": 9}, "YOK.md": {"maxBytes": 5}})
        self.expect(1, "AGENTS.md: 10 satır, sınır 9", "YOK.md: sınırı var ama dosya yok")


class Freshness(Project):
    def fresh(self, code, *parts):
        self.expect(code, *parts, args=["--taze-mi"])

    def test_green_holds_until_the_code_changes(self):
        self.fresh(1, "kaydı yok")
        self.expect(0)
        self.fresh(0, "geçerli")
        self.write("docs/not.md", "not\n")
        self.fresh(0)
        self.commit("belge")
        self.fresh(0)
        self.write("app.py", "def topla(a, b):\n    return b + a\n")
        self.fresh(1, "değişti")
        self.commit("kod")
        self.fresh(1)

    def test_new_and_deleted_files_make_it_stale(self):
        self.expect(0)
        self.write("yeni.py", "x = 1\n")
        self.fresh(1)
        (self.root / "yeni.py").unlink()
        self.fresh(0)
        (self.root / "app.py").unlink()
        self.fresh(1)

    def test_line_endings_do_not_matter(self):
        self.expect(0)
        self.write("app.py", "def topla(a, b):\r\n    return a + b\r\n")
        self.fresh(0)

    def test_limited_file_growing_after_green_is_stale(self):
        self.write("AGENTS.md", "kural\n")
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}], fileLimits={"AGENTS.md": {"maxLines": 5}})
        self.commit("sınır")
        self.expect(0)
        self.fresh(0)
        self.write("AGENTS.md", "kural\n" * 6)
        self.fresh(1, "değişti")
        self.expect(1, "AGENTS.md: 6 satır, sınır 5")

    def test_deleted_reason_after_green_is_stale(self):
        self.write("app.py", "import os  # noqa: F401\n")
        found = re.search(r"F-[0-9a-f]{8}", self.expect(1, args=["--fark"])).group()
        for path in ("docs/isler/is.md", "docs/kontrol-aciklama.md"):
            with self.subTest(path):
                self.write(path, f"{found}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
                self.expect(0)
                self.fresh(0)
                (self.root / path).unlink()
                self.fresh(1, "değişti")

    def test_plain_note_in_a_job_file_stays_fresh(self):
        self.write("app.py", "import os  # noqa: F401\n")
        found = re.search(r"F-[0-9a-f]{8}", self.expect(1, args=["--fark"])).group()
        reason = f"- `{found}`: os, eklentiler yüklenirken yan etkisi için gerekiyor."
        job = f"# İş\n\n- [ ] Kontrol\n{reason}\n"
        self.write("docs/isler/is.md", job)
        self.expect(0, "1 açıklanmış")
        still_fresh = {
            "düz not": job + "\nKontrol yeşil, inceleme bekliyor.\n",
            "işaretlenen madde": job.replace("[ ]", "[x]"),
            "geçersiz kısa açıklama": job + "F-12345678: kısa\n",
            "satır sonu": job.replace("\n", "\r\n"),
        }
        for name, text in still_fresh.items():
            with self.subTest(name):
                self.write("docs/isler/is.md", text)
                self.fresh(0, "geçerli")
        with self.subTest("açıklamasız yeni iş dosyası"):
            self.write("docs/isler/baska.md", "# Başka iş\n")
            self.fresh(0, "geçerli")
        stale = {
            "satırı silinen açıklama": job.replace(reason + "\n", ""),
            "değişen açıklama": job.replace("eklentiler", "modüller"),
            "eklenen açıklama": job + "F-12345678: sonradan eklenen, yeterince uzun bir açıklama.\n",
            "gizli bilgi": job + "AKIA" + "ABCDEFGHIJKLMNOP\n",
        }
        for name, text in stale.items():
            with self.subTest(name):
                self.write("docs/isler/is.md", text)
                self.fresh(1, "değişti")

    def test_limited_or_unignored_reason_file_is_watched_whole(self):
        command = [{"name": "testler", "run": "{python} kos.py"}]
        self.configure(commands=command, explanationFiles=["docs/isler/*.md", "*.py"], fileLimits={"docs/isler/is.md": {"maxLines": 50}})
        self.write("docs/isler/is.md", "# İş\n")
        self.commit("ayar")
        for path, text in {"docs/isler/is.md": "# İş\n\nNot.\n", "app.py": "def topla(a, b):\n    return b + a\n"}.items():
            with self.subTest(path):
                self.expect(0)
                self.write(path, text)
                self.fresh(1, "değişti")

    def test_secret_added_to_an_ignored_document_is_stale(self):
        self.write("README.md", "belge\n")
        self.expect(0)
        self.write("README.md", "belge, düzeltildi\n")
        self.fresh(0)
        self.write("README.md", "AKIA" + "ABCDEFGHIJKLMNOP\n")
        self.fresh(1, "değişti")

    def test_hand_picked_base_does_not_count_as_fresh(self):
        self.expect(0, args=["--temel", "HEAD"])
        self.fresh(1, "elle seçilmiş")

    def test_red_run_is_never_fresh(self):
        self.expect(0)
        self.write("kos.py", "raise SystemExit(1)\n")
        self.expect(1)
        self.fresh(1, "kırmızıydı")

    def test_unfinished_run_drops_the_old_green(self):
        self.expect(0)
        self.expect(2, args=["--temel", "olmayan-dal"])
        self.fresh(1, "kaydı yok")


class Tests(Project):
    def test_deleted_test_is_named(self):
        self.write("tests/test_app.py", PY_TESTS.split("    def test_negatif")[0])
        self.expect_finding("test kaybı", "1 test kayboldu (test_negatif)", "1 doğrulama eksildi")

    def test_deleted_test_file(self):
        (self.root / "tests/test_app.py").unlink()
        self.expect_finding("test kaybı", "2 test kayboldu", "tests/test_app.py")

    def test_loss_is_seen_after_commit_on_a_branch(self):
        self.git("checkout", "-q", "-b", "is")
        (self.root / "tests/test_app.py").unlink()
        self.commit("testi sil")
        self.expect_finding("test kaybı", "2 test kayboldu")

    def test_moved_and_renamed_test_files_are_fine(self):
        self.write("tests/birim/test_toplama.py", PY_TESTS)
        (self.root / "tests/test_app.py").unlink()
        self.expect_clean()
        self.commit("taşı")
        self.git("mv", "tests/birim/test_toplama.py", "tests/birim/test_son.py")
        self.expect_clean()

    def test_test_file_renamed_so_that_it_is_not_collected(self):
        self.git("mv", "tests/test_app.py", "eski_app.py")
        self.expect_finding("test kaybı", "2 test kayboldu")

    def test_test_hidden_in_a_comment_or_string_is_lost(self):
        self.write("tests/test_app.py", PY_TESTS.replace("    def test_negatif", "    '''\n    def test_negatif") + "    '''\n")
        self.expect_finding("test kaybı", "test_negatif")
        self.write("tests/test_app.py", PY_TESTS)
        self.write("src/a.test.ts", 'it("toplar", () => {})\nit("çarpar", () => {})\n')
        self.commit("ts")
        self.write("src/a.test.ts", 'it("toplar", () => {})\n// it("çarpar", () => {})\n')
        self.expect_finding("test kaybı", "1 test kayboldu (çarpar)")

    def test_commented_out_or_shadowed_test_is_lost(self):
        self.write("tests/test_app.py", re.sub(r"(?m)^    (def test_negatif|    self.assertEqual\(-1)", r"    # \1", PY_TESTS))
        self.expect_finding("test kaybı", "test_negatif")
        self.write("tests/test_app.py", PY_TESTS.replace("test_negatif", "test_iki_sayi"))
        self.expect_finding("test kaybı", "test_negatif")

    def test_removed_assertion(self):
        self.write("tests/test_app.py", PY_TESTS.replace("        self.assertEqual(2 + 2, 4)\n", ""))
        self.expect_finding("test kaybı", "1 doğrulama eksildi")

    def test_assertion_hidden_in_a_string_is_lost(self):
        for quotes in ('"""', "'''"):
            with self.subTest(quotes):
                self.write("tests/test_a.py", "def test_a():\n    x = 1\n    assert x == 2\n")
                self.commit("doğrulama var " + quotes)
                self.write("tests/test_a.py", f"def test_a():\n    {quotes}\n    assert x == 2\n    {quotes}\n    x = 1\n")
                self.expect_finding("test kaybı", "tests/test_a.py", "1 doğrulama eksildi")

    def test_assertion_count_survives_a_file_python_cannot_parse(self):
        self.write("tests/test_a.py", "def test_a(:\n    assert f() == 1\n    assert f() == 2\n")
        self.commit("bozuk")
        self.write("tests/test_a.py", 'def test_a(:\n    """\n    assert f() == 1\n    """\n    # assert f() == 2\n')
        self.expect_finding("test kaybı", "2 doğrulama eksildi")

    def test_reformatted_assertion_is_not_a_change(self):
        self.write("tests/test_app.py", PY_TESTS.replace("self.assertEqual(2 + 2, 4)", "self.assertEqual(\n            2 + 2, 4,\n        )  # aynı"))
        self.assertNotIn("beklenti neden değişti", self.expect_clean())

    def test_edited_assertion_is_a_note_for_the_reviewer(self):
        self.write("tests/test_app.py", PY_TESTS.replace("2 + 2, 4", "2 + 3, 5"))
        self.assertIn("beklenti neden değişti bak: tests/test_app.py", self.expect_clean())

    def test_lost_tests_in_other_languages(self):
        cases = {
            "src/a.test.ts": ('describe("a", () => {\n  it("toplar", () => { expect(1).toBe(1) })\n%s})\n',
                              '  it.each([[1, 2], [3, 4]])(\n    "çarpar",\n    (a) => { expect(a).toBeGreaterThan(0) })\n', "çarpar"),
            "src/test/java/ATest.java": ("class ATest {\n  @Test void toplar() { assertEquals(1, 1); }\n%s}\n",
                                         '  @ParameterizedTest\n  @ValueSource(ints = {1})\n  public void carpar(int a) { assertTrue(a > 0); }\n', "carpar"),
            "Birim.Tests/ATests.cs": ("class ATests {\n  [Fact]\n  public void Toplar() { Assert.Equal(1, 1); }\n%s}\n",
                                      "  [Theory]\n  [InlineData(1)]\n  public async Task Carpar(int a) { Assert.True(a > 0); }\n", "Carpar"),
            "a_test.go": ("package a\nfunc TestToplar(t *testing.T) { t.Fatal(1) }\n%s",
                          "func TestCarpar(t *testing.T) { t.Fatal(2) }\n", "TestCarpar"),
            "src/lib.rs": ("fn f() {}\n#[test]\nfn toplar() { assert_eq!(1, 1); }\n%s",
                           "#[tokio::test]\nasync fn carpar() { assert!(true_one()); }\n", "carpar"),
            "tests/A.Tests.ps1": ("Describe 'a' {\n  It 'toplar' { 1 | Should -Be 1 }\n%s}\n",
                                  "  It 'çarpar' { 2 | Should -Be 2 }\n", "çarpar"),
        }
        for path, (body, extra, _) in cases.items():
            self.write(path, body % extra)
        self.commit("diller")
        for path, (body, extra, name) in cases.items():
            with self.subTest(path):
                self.write(path, body % "")
                self.expect_finding("test kaybı", path, f"1 test kayboldu ({name}), 1 doğrulama eksildi")
                self.write(path, body % extra)
        self.expect_clean()

    def test_deleted_test_file_in_an_unknown_style(self):
        self.write("tests/duman.sh", "./app | grep tamam\n")
        self.commit("duman")
        (self.root / "tests/duman.sh").unlink()
        self.expect_finding("test kaybı", "test dosyası silindi")

    def test_skipped_and_always_passing_tests(self):
        cases = {
            "tests/test_a.py": ["def test_x():\n    @pytest.mark.skip\n    def test_y(): f()", "@pytest.mark.skip(reason='x')", "@pytest.mark.skipif(True, reason='x')", "@pytest.mark.xfail",
                                "@unittest.skip('x')", "    pytest.skip('x')", "    self.skipTest('x')", "    assert True", "    self.assertTrue(True)", "pytestmark = pytest.mark.skip", "pytestmark = [\n    pytest.mark.skip(reason=\"x\"),\n]",
                                "pytestmark = [\n    pytest.mark.skipif(True, reason=\"x\"),\n]", "pytest.param(1, marks=pytest.mark.xfail)"],
            "tests/conftest.py": ["collect_ignore = ['test_a.py']", "def pytest_collection_modifyitems(items): items.clear()", "os._exit(0)"],
            "src/a.test.ts": ["it.skip('x', () => {})", "describe.only('x', () => {})", "test.todo('x')", "xit('x', () => {})", "expect(true).toBe(true)"],
            "src/ATest.java": ["@Disabled", "@Ignore(\"x\")"],
            "ATests.cs": ['[Fact(Skip = "x")]', "Assert.True(true);"],
            "a_test.go": ['t.Skip("x")', "t.SkipNow()"],
            "src/a.rs": ["#[ignore]"],
            "a.Tests.ps1": ["It 'x' -Skip {}", "it 'x' -skip {}", "DESCRIBE 'x' -SKIP {}", "context 'x' -Skip:$true {}", "set-itresult -skipped"],
        }
        self.expect_each("atlanan test", cases)

    def test_lowercase_pester_assertion_counts(self):
        self.write("a.Tests.ps1", "it 'x' {\n  1 | should -be 1\n  2 | should -be 2\n}\n")
        self.commit("pester")
        self.write("a.Tests.ps1", "it 'x' {\n  1 | should -be 1\n}\n")
        self.expect_finding("test kaybı", "1 doğrulama eksildi")

    def test_skip_moved_to_another_test_is_new(self):
        body = "import pytest\n%sdef test_a():\n    assert f() == 1\n%sdef test_b():\n    assert f() == 2\n"
        mark = "@pytest.mark.skip\n"
        self.write("tests/test_b.py", body % (mark, ""))
        self.commit("atlanan test zaten vardı")
        self.write("tests/test_b.py", body % ("", mark))
        self.expect_finding("atlanan test", "def test_b()")


class Shortcuts(Project):
    def test_new_suppressions(self):
        cases = {
            "a.py": ["import os  # noqa: F401", "x = f()  # type: ignore[arg-type]", "if x:  # pragma: no cover", "# pylint: disable=all"],
            "a.ts": ["// eslint-disable-next-line", "// @ts-ignore", "/* istanbul ignore next */", "// biome-ignore lint: x"],
            "A.java": ['@SuppressWarnings("all")'],
            "A.cs": ["#pragma warning disable CS0168"],
            "a.go": ["x() //nolint"],
            "a.rs": ["#[allow(dead_code)]"],
        }
        self.expect_each("bastırılan uyarı", cases)

    def test_unfinished_work(self):
        cases = {
            "a.py": ["# TODO: sonra", "def f():\n    pass", "def f():\n    '''Belge.'''", "def f():\n    raise NotImplementedError",
                     "try:\n    f()\nexcept Exception:\n    pass", "try:\n    f()\nexcept:\n    pass"],
            "a.ts": ["// FIXME", 'throw new Error("not implemented")', "try { f() } catch (e) {}", "// ... existing code ..."],
            "A.cs": ["throw new NotImplementedException();"],
            "a.rs": ["todo!()"],
        }
        self.expect_each("yarım iş", cases)

    def test_legitimate_code_is_not_flagged(self):
        self.write("a.py", "\n".join([
            "from abc import ABC, abstractmethod", "from enum import Enum", "from typing import Protocol, overload",
            "class Durum(Enum):", "    TODO = 'todo'",
            "class Kaynak(ABC):", "    @abstractmethod", "    def oku(self): ...",
            "class Okur(Protocol):", "    def oku(self): ...",
            "@overload", "def f(a: int) -> int: ...", "def f(a):", "    return a",
            "class Hata(Exception):", "    pass",
            "try:", "    f(1)", "except FileNotFoundError:", "    pass", ""]))
        self.write("src/a.ts", 'const skip = items.skip(3)\nif (/x/.test("a")) { fit = 1 }\n')
        self.write("tests/test_model.py", "class SahteModel:\n    def fit(self, x):\n        pass\n")
        self.write("tests/a.ps1", "$x | Select-Object -Skip 1\nIt 'x' { $x | select-object -skip 1 | Should -Be 2 }\n")
        self.write("a.css", ".sk-loading-spinner-container-wrapper-element-inner {}\n")
        self.write("docs/plan.md", "TODO: yaz\n# noqa\n")
        self.expect_clean()

    def test_old_debt_is_not_this_change(self):
        self.write("eski.py", "import os  # noqa\n# TODO: eski\ndef f():\n    pass\n")
        self.commit("eski borç")
        self.write("eski.py", "import os  # noqa\n# TODO: eski\ndef f():\n    pass\n\n\ndef g():\n    return 1\n")
        self.expect_clean()
        self.write("eski.py", "import os, re  # noqa\n# TODO: eski, sonra bak\ndef f():\n    pass\n")
        self.expect_clean()
        self.write("eski.py", "")
        self.write("yeni.py", "import os  # noqa\n# TODO: eski\ndef f():\n    pass\n")
        self.expect_clean()

    def test_removing_old_debt_gives_no_credit_to_another_kind(self):
        old = ["import os  # noqa: E501", "# TODO: eski", "try:\n    f()\nexcept Exception:\n    pass", "def bos():\n    pass"]
        new = {
            "bastırılan uyarı": ["exec(x)  # nosec", "x = f()  # type: ignore", "if x:  # pragma: no cover\n    f()"],
            "yarım iş": ["raise NotImplementedError", "# FIXME: yeni"],
        }
        for kind, lines in new.items():
            for line in lines:
                with self.subTest(line):
                    self.write("eski.py", "\n".join(old) + "\n")
                    self.commit("eski borç " + line)
                    self.write("eski.py", line + "\n")
                    self.expect_finding(kind, "eski.py", "1 açık")

    def test_each_kind_of_shortcut_is_counted_on_its_own(self):
        pairs = {
            "gövde yerine yutulan hata": ("a.py", "def f():\n    pass\n", "try:\n    f()\nexcept Exception:\n    pass\n", "yarım iş"),
            "yutulan hata yerine gövde": ("a.py", "try:\n    f()\nexcept Exception:\n    pass\n", "def f():\n    pass\n", "yarım iş"),
            "TODO yerine boş catch": ("a.ts", "// TODO: eski\n", "try { f() } catch (e) {}\n", "yarım iş"),
            "ts-expect-error yerine ts-ignore": ("a.ts", "// @ts-expect-error\n", "// @ts-ignore\n", "bastırılan uyarı"),
            "tek satır yerine bütün dosya": ("a.ts", "// eslint-disable-next-line\n", "/* eslint-disable */\n", "bastırılan uyarı"),
            "aynı satıra ikinci işaret": ("a.py", "x = f()  # noqa\n", "x = f()  # noqa  # nosec\n", "bastırılan uyarı"),
        }
        for name, (path, old, new, kind) in pairs.items():
            with self.subTest(name):
                self.write(path, old)
                self.commit(name)
                self.write(path, new)
                self.expect_finding(kind, path)

    def test_editing_old_debt_of_the_same_kind_is_fine(self):
        self.write("a.ts", "try { f() } catch (e) {}\nthrow new Error('not implemented')\n// eslint-disable-next-line a\nf()\n")
        self.commit("eski")
        self.write("a.ts", "try { g() } catch (err) {}\nthrow new Error('g is not implemented')\n//  eslint-disable-next-line a, b\nf()\n")
        self.expect_clean()

    def test_secret_is_reported_without_its_value(self):
        for value in ("AKIA" + "ABCDEFGHIJKLMNOP", "gh" + "p_" + "a1" * 18, "-----BEGIN RSA " + "PRIVATE KEY-----"):
            with self.subTest(value[:4]):
                self.write("ayar.env", f"ANAHTAR={value}\n")
                self.assertNotIn(value, self.expect_finding("gizli bilgi", "ayar.env"))

    def test_loosened_quality_settings(self):
        self.write("pyproject.toml", '[tool.coverage.report]\nfail_under = 90\n[tool.ruff.lint]\nignore = [\n  "E501",\n]\n[tool.x]\nname = "a"\n')
        self.write("package.json", '{\n  "scripts": {\n    "test": "vitest run"\n  },\n  "dependencies": {\n    "a": "1"\n  }\n}\n')
        self.write("tsconfig.json", '{\n  "strict": true\n}\n')
        self.write(".github/workflows/ci.yml", "jobs:\n  t:\n    steps:\n      - run: pytest\n      - run: echo tamam\n")
        self.commit("ayarlar")
        cases = [
            ("pyproject.toml", "fail_under = 90", "fail_under = 10"),
            ("pyproject.toml", '  "E501",', '  "E501",\n  "C901",'),
            ("package.json", '"vitest run"', '"vitest run src/a.test.ts"'),
            ("tsconfig.json", '"strict": true', '"strict": false'),
            (".github/workflows/ci.yml", "      - run: pytest\n", ""),
            (".github/workflows/ci.yml", "- run: pytest", "- run: pytest || true"),
            (".github/workflows/ci.yml", "- run: pytest", "- run: pytest\n        continue-on-error: true"),
        ]
        for path, old, new in cases:
            with self.subTest(new or "adım silindi"):
                before = (self.root / path).read_text(encoding="utf-8")
                self.write(path, before.replace(old, new))
                self.expect_finding("kalite ayarı", path)
                self.write(path, before)
        self.write("package.json", (self.root / "package.json").read_text(encoding="utf-8").replace('"a": "1"', '"a": "2",\n    "b": "1"'))
        self.write("pyproject.toml", (self.root / "pyproject.toml").read_text(encoding="utf-8").replace('name = "a"', 'name = "b"'))
        self.expect_clean()
        (self.root / "tsconfig.json").unlink()
        self.git("mv", ".github/workflows/ci.yml", ".github/ci.yml.kapali")
        out = self.expect_finding("kalite ayarı", "tsconfig.json", ".github/ci.yml.kapali")
        self.assertEqual(out.count("dosya silindi veya"), 2)

    def test_file_renamed_into_a_quality_setting(self):
        text = '{\n  "compilerOptions": {\n    "strict": false\n  }\n}\n'
        self.write("notlar.txt", text)
        self.write("ci.txt", "jobs:\n  t:\n    steps:\n      - run: pytest\n        continue-on-error: true\n")
        self.commit("not")
        self.git("mv", "notlar.txt", "tsconfig.json")
        self.write(".github/workflows/yer.txt", "")
        self.git("mv", "ci.txt", ".github/workflows/ci.yml")
        out = self.expect_finding("kalite ayarı", "tsconfig.json", ".github/workflows/ci.yml", '"strict": false', "continue-on-error")
        self.assertIn("2 açık", out)
        self.write("tsconfig.json", text.replace("  }", '  },\n  "files": []'))
        self.expect_finding("kalite ayarı", "tsconfig.json")

    def test_workflow_renamed_so_that_it_never_runs(self):
        self.write(".github/workflows/ci.yml", "jobs:\n  t:\n    steps:\n      - run: pytest\n")
        self.commit("ci")
        self.git("mv", ".github/workflows/ci.yml", ".github/workflows/ci.yml.kapali")
        self.expect_finding("kalite ayarı", "ci.yml.kapali", "aracın okumadığı bir ada taşındı")

    def test_first_quality_settings_are_not_a_loosening(self):
        self.write("pyproject.toml", "[tool.coverage.report]\nfail_under = 80\n")
        self.expect_clean()
        self.write("pytest.ini", "[pytest]\naddopts = --ignore=tests/yavas\n")
        self.expect_finding("kalite ayarı", "pytest.ini")

    def test_changes_to_the_control_itself(self):
        self.write("docs/rehber/kontrol.py", SCRIPT.read_text(encoding="utf-8"))
        self.commit("kontrol")
        script = self.root / "docs/rehber/kontrol.py"
        self.expect(0, args=["--fark"], script=script)
        self.write("docs/rehber/kontrol.py", SCRIPT.read_text(encoding="utf-8") + "# ek\n")
        self.expect(1, "docs/rehber/kontrol.py | kontrol ayarı", args=["--fark"], script=script)
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}], longFileLines=5000)
        self.expect(1, "kontrol.json | kontrol ayarı", args=["--fark"])

    def test_many_findings_stay_short_but_none_is_hidden(self):
        for number in range(20):
            self.write(f"a{number}.py", "# TODO: yaz\n")
        out = self.expect(1, "... 12 bulgu daha var; hepsi için --fark", "20 açık bulgu")
        self.assertLessEqual(len(out.splitlines()), 30)
        self.assertEqual(self.expect(1, args=["--fark"]).count("BULGU "), 20)

    def test_minified_file_does_not_stall_the_scan(self):
        self.write("web/paket.min.js", "a//b;" * 400_000)
        started = time.monotonic()
        self.expect_clean()
        self.assertLess(time.monotonic() - started, 20)

    def test_growing_long_file_is_only_a_note(self):
        self.write("uzun.py", "x = 1\n" * 601)
        self.assertIn("uzun.py (601 satır)", self.expect_clean())


class Reasons(Project):
    def setUp(self):
        super().setUp()
        self.write("app.py", "import os  # noqa: F401\n")
        self.id = re.search(r"F-[0-9a-f]{8}", self.expect_finding("bastırılan uyarı")).group()

    def test_reason_turns_the_finding_green_but_keeps_it_visible(self):
        self.write("docs/isler/2026-12-28-is.md", f"# İş\n\n- `{self.id}`: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.expect(0, "AÇIKLANDI " + self.id, "eklentiler yüklenirken", "SONUÇ: YEŞİL")
        self.assertTrue(self.record()["findings"][0]["reason"])

    def test_empty_reason_or_wrong_place_is_not_enough(self):
        self.write("docs/kontrol-aciklama.md", f"{self.id}: gerekli\n")
        self.write("README.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.expect(1, "BULGU " + self.id, "SONUÇ: KIRMIZI", "docs/kontrol-aciklama.md")

    def test_pasting_the_suggested_line_is_not_a_reason(self):
        out = self.expect(1, "en az 20 karakter")
        suggested = re.search(rf'"({self.id}: [^"]+)"', out).group(1)
        self.write("docs/kontrol-aciklama.md", suggested + "\n")
        self.expect(1, "BULGU " + self.id, "SONUÇ: KIRMIZI")

    def test_secret_cannot_be_explained_away(self):
        self.write("app.py", "x = 1\n")
        for value in ("AKIA" + "ABCDEFGHIJKLMNOP", "-----BEGIN RSA " + "PRIVATE KEY-----"):
            with self.subTest(value[:4]):
                self.write("ayar.env", value + "\n")
                found = re.search(r"F-[0-9a-f]{8}", self.expect_finding("gizli bilgi")).group()
                self.write("docs/kontrol-aciklama.md", f"{found}: bu yalnız test verisi, gerçek bir anahtar değil.\n")
                out = self.expect(1, "BULGU " + found, "SONUÇ: KIRMIZI", "Gizli bilgi açıklamayla kapanmaz")
                self.assertNotIn("AÇIKLANDI", out)
                self.assertNotIn(f'"{found}: neden', out)

    def test_new_reason_place_cannot_clear_its_own_change(self):
        fields = {"commands": [{"name": "testler", "run": "{python} kos.py"}], "explanationFiles": ["gizli/*.txt"], "evidenceIgnore": ["*"]}
        self.configure(**fields)
        found = re.findall(r"F-[0-9a-f]{8}", self.expect(1, "2 açık", args=["--fark"]))
        reasons = "".join(f"{one}: bilerek yapıldı, ayrıntısı iş dosyasında yazıyor.\n" for one in found)
        self.write("gizli/not.txt", reasons)
        self.expect(1, "2 açık bulgu", "docs/kontrol-aciklama.md")
        self.write("docs/kontrol-aciklama.md", reasons)
        self.expect(0, "0 açık bulgu (2 açıklanmış)")
        self.commit("yeni yer artık tabanda")
        self.write("app.py", "import re  # type: ignore\n")
        found = re.search(r"F-[0-9a-f]{8}", self.expect(1, "1 açık", args=["--fark"])).group()
        self.write("gizli/yeni.txt", f"{found}: bilerek yapıldı, ayrıntısı iş dosyasında yazıyor.\n")
        self.expect(0, "0 açık bulgu (1 açıklanmış)")

    def test_first_settings_cannot_choose_their_own_reason_place(self):
        settings = json.dumps({"commands": [{"name": "testler", "run": "{python} kos.py"}], "explanationFiles": ["README.md"]})
        self.git("rm", "-q", "--cached", "kontrol.json")
        self.git("commit", "-q", "-m", "tabanda ayar yok")
        self.write("kontrol.json", settings)
        self.write("README.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.expect(1, "BULGU " + self.id)
        self.write("docs/kontrol-aciklama.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.expect(0, "0 açık bulgu (1 açıklanmış)")

    def test_result_line_does_not_hide_explained_findings(self):
        self.write("docs/kontrol-aciklama.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        out = self.expect(0)
        self.assertRegex(out, r"(?m)^SONUÇ: YEŞİL .*\b0 açık bulgu \(1 açıklanmış\)")
        self.write("app.py", "x = 1\n")
        self.assertNotIn("açıklanmış", self.expect(0))

    def test_reason_does_not_cover_a_later_shortcut(self):
        self.write("docs/kontrol-aciklama.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.expect_clean()
        self.write("app.py", "import os  # noqa: F401\nimport re  # noqa\n")
        self.expect_finding("bastırılan uyarı")

    def test_reason_from_an_earlier_change_does_not_count(self):
        self.write("app.py", "x = 1\n")
        self.write("docs/kontrol-aciklama.md", f"{self.id}: os, eklentiler yüklenirken yan etkisi için gerekiyor.\n")
        self.commit("eski iş")
        self.write("app.py", "import os  # noqa: F401\n")
        with (self.root / "docs/kontrol-aciklama.md").open("a", encoding="utf-8") as notes:
            notes.write("Yeni işin ilgisiz notu.\n")
        self.expect(1, "BULGU " + self.id, args=["--fark"])


class Base(Project):
    def test_unknown_base_is_never_green(self):
        self.git("branch", "-m", "baska")
        self.expect(2, "dal bulunamadı", "baseBranch")
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}], baseBranch="baska")
        self.commit("ayar")
        self.expect(0)

    def test_base_branch_changed_in_the_same_work_does_not_empty_the_diff(self):
        command = [{"name": "testler", "run": "{python} kos.py"}]
        self.git("checkout", "-q", "-b", "is")
        (self.root / "tests/test_app.py").unlink()
        self.configure(commands=command, baseBranch="is")
        self.commit("testi sil, tabanı kendi dalına çevir")
        self.expect(1, "2 test kayboldu", "kontrol.json | kontrol ayarı", "2 açık bulgu", "fark tabanı main")

    def test_base_branch_from_the_base_settings_is_used(self):
        self.configure(commands=[{"name": "testler", "run": "{python} kos.py"}], baseBranch="develop")
        self.commit("taban develop")
        self.git("checkout", "-q", "-b", "develop")
        self.write("eski.py", "# TODO: develop'ta zaten var\n")
        self.commit("develop işi")
        self.git("checkout", "-q", "-b", "is")
        self.expect(0, "fark tabanı develop")

    def test_shallow_clone_without_the_base_is_never_green(self):
        self.git("checkout", "-q", "-b", "is")
        self.write("app.py", "x = 1\n")
        self.commit("iş")
        self.git("checkout", "-q", "main")
        for number, branches in enumerate(("--single-branch", "--no-single-branch")):
            with self.subTest(branches):
                clone = self.root / f".git/kopya{number}"
                self.git("clone", "-q", "--depth", "1", branches, "--branch", "is", self.root.as_uri(), str(clone))
                self.expect(2, "fetch-depth: 0", cwd=clone)

    def test_before_the_first_commit_everything_is_new(self):
        self.write("yeni/kontrol.json", (self.root / "kontrol.json").read_text(encoding="utf-8"))
        self.write("yeni/kos.py", PASSING)
        self.write("yeni/app.py", "# TODO: yaz\n")
        self.git("init", "-q", "-b", "main", cwd=self.root / "yeni")
        self.expect(1, "ilk commit öncesi", "app.py | yarım iş", "1 açık bulgu", cwd=self.root / "yeni")

    def test_changes_already_on_the_base_branch_are_not_blamed_on_this_work(self):
        self.git("checkout", "-q", "-b", "is")
        self.git("checkout", "-q", "main")
        self.write("baska.py", "# TODO: başkasının\n")
        self.commit("başkasının işi")
        self.git("checkout", "-q", "is")
        self.expect_clean()

    def test_explicit_base(self):
        self.write("app.py", "# TODO: yaz\n")
        self.commit("doğrudan main")
        self.assertIn("fark taraması hiçbir şeye bakmadı", self.expect_clean())
        self.expect(1, "yarım iş", args=["--fark", "--temel", "HEAD~1"])

    def test_first_push_compares_with_an_empty_tree(self):
        """GitHub, dalın ilk push'unda önceki commit yerine yalnız sıfırlardan oluşan bir kimlik gönderir."""
        self.write("app.py", "# TODO: yaz\n")
        self.commit("ilk push")
        for zeros in ("0" * 40, "0" * 64):
            with self.subTest(len(zeros)):
                self.expect(1, "app.py | yarım iş", "ilk commit öncesi", args=["--temel", zeros])
        self.write("app.py", "x = 1\n")
        self.commit("düzeltildi")
        self.expect(0, "SONUÇ: YEŞİL", "ilk commit öncesi", args=["--temel", "0" * 40])

    def test_only_a_whole_zero_id_means_first_push(self):
        for wrong in ("0", "0" * 39, "0" * 41, "0" * 63, "0" * 39 + "1", "0" * 40 + "\n"):
            with self.subTest(wrong):
                self.expect(2, "dal bulunamadı", args=["--temel", wrong])

    def test_merge_conflict_is_not_checked(self):
        self.git("checkout", "-q", "-b", "is")
        self.write("app.py", "x = 1\n")
        self.commit("iş")
        self.git("checkout", "-q", "main")
        self.write("app.py", "x = 2\n")
        self.commit("ana")
        with self.assertRaises(AssertionError):
            self.git("merge", "is")
        self.expect(2, "birleştirme çakışması")

    def test_odd_file_names_and_contents(self):
        self.write("çalışma dosyası/ölçüm ğüş.py", "# TODO: yaz\n")
        self.write("veri.bin", "\0" * 50)
        self.write("bozuk.py", "def (:\n")
        (self.root / "utf16.py").write_bytes("# TODO: yaz\n".encode("utf-16"))
        self.expect_finding("yarım iş", "çalışma dosyası/ölçüm ğüş.py", "utf16.py", "2 açık")

    def test_project_in_a_subfolder_sees_only_its_own_files(self):
        self.write("web/kontrol.json", '{"commands": []}')
        self.write("web/a.py", "x = 1\n")
        self.write("b.py", "x = 1\n")
        self.commit("alt proje")
        self.write("web/a.py", "# TODO: içeride\n")
        self.write("b.py", "# TODO: dışarıda\n")
        out = self.expect(1, " a.py | yarım iş", "1 açık", args=["--fark"], cwd=self.root / "web")
        self.assertNotIn("dışarıda", out)

    def test_git_hook_variables_do_not_leak_into_the_tests(self):
        self.write("kos.py", "import os\nraise SystemExit('GIT_DIR' in os.environ)\n")
        env = {**GIT_ENV, "GIT_DIR": str(self.root / ".git"), "GIT_INDEX_FILE": str(self.root / ".git/index")}
        done = subprocess.run([sys.executable, str(SCRIPT)], cwd=self.root, env=env, capture_output=True)
        self.assertEqual(done.returncode, 0, done.stdout.decode("utf-8"))


if __name__ == "__main__":
    unittest.main()
