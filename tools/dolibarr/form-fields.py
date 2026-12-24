#!/usr/bin/env python3
"""Print the fields of one HTML form as JSON, the way a browser would send them.

Dolibarr's setup pages save their whole form at once and empty every field a request leaves out,
so a script that changes one field has to send all the others back as they stand.

Usage: form-fields.py FORM_NAME < page.html

The output is a list of {"name", "type", "value"} in page order. Buttons, disabled fields and
unchecked boxes are left out. An older Python reads markup inside a text area as tags, which would
alter the value, so it is refused there. A newer one keeps it as text.
"""

import json
import sys
from html.parser import HTMLParser

BUTTONS = ("button", "image", "reset", "submit")


class FormParser(HTMLParser):
    """Collects the fields of the form called form_name."""

    def __init__(self, form_name):
        super().__init__()
        self.form_name = form_name
        self.found = False
        self.inside = False
        self.fields = []
        self.textarea = None
        self.select = None
        self.option = None

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)

        if self.textarea is not None:
            raise ValueError(f"the text area {self.textarea['name']} holds markup")

        # A form inside a form does not exist for a browser, so only the outer one counts.
        if tag == "form" and not self.inside:
            self.inside = attributes.get("name") == self.form_name
            self.found = self.found or self.inside

        if not self.inside:
            return

        if tag == "input":
            self.add_input(attributes)
        elif tag == "textarea":
            self.textarea = {**attributes, "name": attributes.get("name"), "text": ""}
        elif tag == "select":
            self.select = {**attributes, "options": []}
        elif tag == "option" and self.select is not None:
            self.option = {**attributes, "text": ""}
            self.select["options"].append(self.option)

    def handle_data(self, data):
        if self.textarea is not None:
            self.textarea["text"] += data
        elif self.option is not None:
            self.option["text"] += data

    def handle_endtag(self, tag):
        if tag == "textarea" and self.textarea is not None:
            self.add(self.textarea, "textarea", self.textarea["text"])
            self.textarea = None
        elif self.textarea is not None:
            raise ValueError(f"the text area {self.textarea['name']} holds markup")
        elif tag == "option":
            self.option = None
        elif tag == "select" and self.select is not None:
            self.add_select()
            self.select = self.option = None
        elif tag == "form":
            self.inside = False

    def add(self, attributes, kind, value):
        """Keep one field, unless a browser would not send it."""
        if attributes.get("name") and "disabled" not in attributes:
            self.fields.append({"name": attributes["name"], "type": kind, "value": value})

    def add_input(self, attributes):
        kind = (attributes.get("type") or "text").lower()

        if kind in ("checkbox", "radio"):
            if "checked" in attributes:
                self.add(attributes, kind, attributes.get("value", "on"))
        elif kind not in BUTTONS:
            self.add(attributes, kind, attributes.get("value") or "")

    def add_select(self):
        """A list without a chosen entry sends its first one."""
        options = self.select["options"]
        chosen = [option for option in options if "selected" in option][-1:]
        chosen = chosen or [option for option in options if "disabled" not in option][:1]

        for option in chosen:
            if "disabled" not in option:
                self.add(self.select, "select", option.get("value", option["text"].strip()))


def main():
    if len(sys.argv) != 2:
        sys.exit("Usage: form-fields.py FORM_NAME < page.html")

    parser = FormParser(sys.argv[1])

    # Read as bytes, because text mode would turn the CRLF of a stored text area into LF.
    try:
        parser.feed(sys.stdin.buffer.read().decode("utf-8"))
        parser.close()
    except ValueError as error:
        sys.exit(f"Cannot read the form {sys.argv[1]}: {error}")

    if not parser.found:
        sys.exit(f"The page has no form called {sys.argv[1]}.")

    json.dump(parser.fields, sys.stdout, ensure_ascii=False)


if __name__ == "__main__":
    main()
