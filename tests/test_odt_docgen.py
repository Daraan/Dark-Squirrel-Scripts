"""The committed 0.81 manual must be exactly what tools/odt_docgen.py produces."""
import contextlib
import io
import os
import sys
import tempfile
import unittest
import zipfile
from unittest import mock

from tools import odt_docgen


class GeneratorMatchesCommittedManual(unittest.TestCase):
    def test_committed_odt_is_the_generator_output(self):
        with tempfile.TemporaryDirectory() as tmp:
            built = os.path.join(tmp, 'manual.odt')
            with mock.patch.object(sys, 'argv', ['odt_docgen.py', '--dst', built]), \
                    contextlib.redirect_stdout(io.StringIO()) as log:
                self.assertEqual(odt_docgen.main(), 0, log.getvalue())
            with zipfile.ZipFile(built) as new, zipfile.ZipFile(odt_docgen.DST) as committed:
                self.assertEqual(new.namelist(), committed.namelist())
                for name in new.namelist():
                    self.assertTrue(
                        new.read(name) == committed.read(name),
                        '%s differs: change tools/odt_docgen.py and regenerate, '
                        'do not edit the .odt' % name)


if __name__ == '__main__':
    unittest.main()
