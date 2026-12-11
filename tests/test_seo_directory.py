"""Directory SEO: un paese scritto come codice o come nome deve dare UNA pagina paese per lingua."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parents[1] / "tools" / "build_seo_pages.py"


def track(slug, name, city, address, country, lat=None, lon=None):
    return {"id": slug, "slug": slug, "name": name, "city": city, "address": address,
            "country": country, "latitude": lat, "longitude": lon}


DATA = {"tracks": [
    track("pista-melzo", "Pista Melzo", "Melzo", "Via Primo Maggio 31, 20066 Melzo (MI)", "IT", 45.50, 9.42),
    # Dato reale di prod: nome paese, sigla in coda alla citta', niente (FE) e niente coordinate.
    track("rc-model-club-di", "Mini Autodromo del Delta", "Lagosanto Fe", "via zucconelli 41/a", "ITALY"),
]}


class SeoDirectoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        out = Path(cls.tmp.name)
        (out / "data.json").write_text(json.dumps(DATA), encoding="utf-8")
        subprocess.run([sys.executable, str(SCRIPT), "--data", str(out / "data.json"), "--out", str(out / "web")],
                       check=True, capture_output=True)
        cls.web = out / "web"

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def html(self, path):
        return (self.web / path / "index.html").read_text(encoding="utf-8")

    def test_one_italy_page_per_language(self):
        self.assertEqual(sorted(d.name for d in (self.web / "modellismo-rc").iterdir() if d.is_dir()), ["italia"])
        self.assertEqual(sorted(d.name for d in (self.web / "en/rc").iterdir() if d.is_dir()), ["italy"])

    def test_italy_page_lists_both_tracks(self):
        for path in ("modellismo-rc/italia", "en/rc/italy"):
            page = self.html(path)
            self.assertIn("/pista-melzo/", page, path)
            self.assertIn("/rc-model-club-di/", page, path)

    def test_lagosanto_in_emilia_romagna_fe(self):
        for path in ("modellismo-rc/italia/emilia-romagna", "en/rc/italy/emilia-romagna"):
            self.assertIn("/rc-model-club-di/", self.html(path), path)
        self.assertIn("Lagosanto (FE)", self.html("piste/rc-model-club-di"))


if __name__ == "__main__":
    unittest.main()
