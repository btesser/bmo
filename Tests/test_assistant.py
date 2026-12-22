from pathlib import Path
import os
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Resources"))
from assistant import Listener, Models, RATE, FRAME
import numpy as np


class Quiet:
    def reset_states(self):
        pass

    def __call__(self, frame, rate):
        return np.float32(0)


class WakeTests(unittest.TestCase):
    def setUp(self):
        self.events = []
        self.listener = Listener(Quiet(), None, lambda event, **fields: self.events.append((event, fields)))

    def test_wake_and_question(self):
        for words in ["Hey, BMO!", "Hey Bee Mo.", "Hey Beemo", "Hey B.M.O."]:
            self.listener.reset(False)
            self.listener.transcript(words)
            self.assertEqual(self.events.pop(), ("listening", {}))
            self.listener.transcript("Where is the moon?")
            self.assertEqual(self.events.pop(), ("question", {"text":"Where is the moon?"}))

    def test_only_wake_prefix_passes(self):
        for words in ["Hi BMO", "Hey buddy", "Hey be more careful.", "They said hey BMO.", ""]:
            self.listener.transcript(words)
        self.assertEqual(self.events, [])
        self.listener.transcript("Hey BMO, what is blue?")
        self.assertEqual(self.events, [("question", {"text":"what is blue?"})])
        self.assertFalse(self.listener.enabled)

    def test_sleep_and_timeout(self):
        self.listener.reset(True)
        self.listener.transcript("Go to sleep.")
        self.listener.transcript("Do you hear me?")
        self.assertEqual(self.events, [("standby", {})])
        self.listener.reset(True)
        for _ in range(12 * RATE // FRAME + 2):
            self.listener.frame(np.zeros(FRAME, np.float32))
        self.assertFalse(self.listener.awake)
        self.assertEqual(self.events[-1], ("standby", {}))


@unittest.skipUnless(os.environ.get("BMO_STUDIO_EXAMPLES"), "Requires Studio reference renders")
class StorytellerTests(unittest.TestCase):
    def test_two_readings_match_studio(self):
        import soundfile as sf
        examples = Path(os.environ["BMO_STUDIO_EXAMPLES"])
        worker = Models(Path.home() / "Library/Application Support/BMO Face", interactive=False)
        for name, text in [
            ("Storyteller", "Hey! I made you a little song. Do you want to hear it? Okay, close your eyes!"),
            ("Sandwich", "Hello, this is BMO! Your sandwich is ready. I gave it a little hat, so you know which one is yours."),
        ]:
            with self.subTest(name=name):
                expected, rate = sf.read(examples / (name + ".wav"))
                actual = worker.render(text)
                self.assertEqual(rate, 40000)
                self.assertEqual(len(actual), len(expected))
                # Allow small numerical differences between MLX and NumPy builds.
                self.assertGreater(np.corrcoef(actual, expected)[0, 1], .999)


if __name__ == "__main__":
    unittest.main()
