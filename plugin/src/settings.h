#pragma once

#include <windows.h>

// Einstellungsdialog der Plugin-Liste (eigener Thread mit eigener Nachrichtenschleife).
// ears: -1 links, 0 beide, 1 rechts für Telefon, Funk Kanal 1, Funk Kanal 2. true = gespeichert.
bool EditEars(int ears[3]);
