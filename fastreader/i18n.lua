-- Keep KOReader translations when available; provide the fork's Polish strings locally.
local gettext = require("gettext")
local polish = {
    ["Recognition point (whole group)"] = "Punkt rozpoznania (cała grupa)",
    ["One Speeedy recognition point for the whole group, including multiple words."] =
        "Jeden punkt rozpoznania Speeedy dla całej grupy, również kilku słów.",
    ["Pivot position"] = "Pozycja wyróżnionej litery",
    ["Early"] = "Wcześniejsza", ["Balanced"] = "Standardowa", ["Late"] = "Późniejsza",
    ["Pivot offset (%)"] = "Przesunięcie punktu (%)",
    ["Pivot highlight color"] = "Kolor wyróżnionej litery",
    ["Speeedy red"] = "Czerwień Speeedy", ["Black"] = "Czarny", ["Blue"] = "Niebieski",
    ["Peripheral context"] = "Kontekst wokół grupy",
    ["Context words each side"] = "Słowa kontekstu po każdej stronie",
    ["Context words each side: %1"] = "Słowa kontekstu po każdej stronie: %1",
    ["Number of context words outside each side of the group (1-3)"] =
        "Liczba słów kontekstu przed grupą i po niej (1–3)",
    ["Previous and following words are context only; they are not part of the active group."] =
        "Poprzednie i następne słowa są tylko kontekstem, poza aktywną grupą.",
    ["Fast DU · monochrome pivot"] = "Szybko (DU) · czarny punkt",
    ["Color / quality · slower"] = "Kolor / jakość · wolniej",
    ["DU/A2 show a bold black pivot. Color / quality uses the selected color on a color screen and may refresh more slowly."] =
        "DU/A2 wyróżniają literę pogrubieniem na czarno. Kolor / jakość używa wybranego koloru na ekranie kolorowym i może odświeżać wolniej.",
    ["The group, focus marker and optional peripheral context remain. Tap to pause and show controls."] =
        "Pozostaje grupa, punkt skupienia i opcjonalny kontekst. Dotknij ekranu, aby zatrzymać i pokazać przyciski.",
    ["Smart Speed"] = "Smart Speed",
    ["Speeedy + Smart Speed"] = "Speeedy + Smart Speed",
    ["Speeedy factory timing"] = "Fabryczne tempo Speeedy",
    ["Speeedy timing"] = "Rytm Speeedy",
    ["Punctuation pause multiplier"] = "Mnożnik pauz interpunkcyjnych",
    ["Paragraph multiplier"] = "Mnożnik początku akapitu",
    ["Comma as sentence pause"] = "Przecinek jak koniec zdania",
    ["Pause after closing aside"] = "Pauza po zamknięciu wtrącenia",
    ["Speed ramp (30 words)"] = "Stopniowe przyspieszanie (30 słów)",
    ["Ramp target WPM"] = "Docelowe tempo przyspieszania",
    ["Speeedy factory timing resets to 300 WPM with Smart Speed off. Other profiles keep your WPM."] =
        "Profil fabryczny ustawia 300 sł./min i wyłącza Smart Speed. Inne profile zachowują Twoje tempo.",
    ["Speeedy rules: short/common words at 130% speed, 6–7 characters at 90%, " ..
        "8 or more at 75%. Numbers use the same rules. Punctuation pauses are separate."] =
        "Reguły Speeedy: krótkie/częste słowa przy 130% tempa, 6–7 znaków przy 90%, " ..
        "od 8 znaków przy 75%. Liczby podlegają tym samym regułom. Pauzy są niezależne.",
    ["Uses the Speeedy timing algorithm. " ..
        "The punctuation multiplier scales extra time: default 2 means 3× for a period " ..
        "and 1.8× for a comma. Paragraphs multiply the first word by 1.8; closing asides " ..
        "multiply by 1.15. These factors stack. Smart Speed is optional. " ..
        "No minimum exposure, numeric bonus or extra warm-up is added."] =
        "Algorytm tempa Speeedy. Mnożnik pauz skaluje dodatkowy czas: domyślne 2 daje " ..
        "3× czas przy kropce i 1,8× przy przecinku. Początek akapitu mnoży czas przez 1,8, " ..
        "zamknięcie wtrącenia przez 1,15. Mnożniki łączą się. Smart Speed jest opcjonalne. " ..
        "Bez minimalnej ekspozycji, premii dla liczb ani dodatkowej rozgrzewki.",
    ["‹ Book"] = "‹ Książka", ["Settings"] = "Ustawienia",
    ["%1 WPM"] = "%1 sł./min",
    ["Recognition point (one word)"] = "Punkt rozpoznania (jedno słowo)",
    ["Aligns one word at a time to its recognition point. Enabling this selects " ..
        "one-word reading; choosing a group disables alignment."] =
        "Wyrównuje pojedyncze słowa do punktu rozpoznania. Włączenie wybiera jedno słowo; " ..
        "wybór grupy wyłącza wyrównanie.",
    ["Paused · %1 / %2 on this page"] = "Pauza · %1 / %2 na tej stronie",
    ["Adaptive timing"] = "Rytm czytania",
    ["Long words"] = "Długie słowa",
    ["Short/common word boost (%)"] = "Przyspieszenie krótkich / częstych (%)",
    ["Numbers"] = "Liczby", ["Comma / semicolon pause"] = "Pauza przy przecinku / średniku",
    ["Sentence pause"] = "Pauza na końcu zdania",
    ["Paragraph pause"] = "Pauza na końcu akapitu",
    ["Closing parenthesis pause"] = "Pauza po zamknięciu nawiasu",
    ["Minimum word time (ms)"] = "Minimalny czas słowa (ms)",
    ["Overall extra-time strength"] = "Ogólna siła wydłużania",
    ["How timing works"] = "Jak działa rytm czytania",
    ["Hide controls while reading"] = "Ukrywaj sterowanie podczas czytania",
    ["Only the word and focus marker remain. Tap anywhere to pause and show controls."] =
        "Zostają tylko słowo i punkt skupienia. Dotknij ekranu, aby zatrzymać i pokazać sterowanie.",
    ["Long words and numbers get more time; short and common Polish/English words " ..
        "can pass faster. Timing is heuristic, not a measure of comprehension."] =
        "Długie słowa i liczby dostają więcej czasu, a krótkie i częste słowa polskie / angielskie " ..
        "mogą przechodzić szybciej. To reguły tempa, nie pomiar rozumienia.",
    ["Long-word and number values are weights: " ..
        "0 disables them, 1 is normal. Pause values add base-word durations. " ..
        "At 300 WPM, a sentence pause of 1 adds 200 ms. " ..
        "The minimum time limits very brief words on e-ink. " ..
        "Disable Adaptive pacing for strictly constant timing."] =
        "Wagi długich słów i liczb: 0 wyłącza, 1 to zwykła siła. " ..
        "Pauzy dodają wielokrotność czasu bazowego słowa. Przy 300 sł./min " ..
        "pauza zdania równa 1 dodaje 200 ms. Minimalny czas zapobiega bardzo " ..
        "krótkim ekspozycjom na e-inku. Wyłącz Tempo adaptacyjne, aby uzyskać stały rytm.",
    ["%1–%2 / %3 · this page"] = "%1–%2 / %3 · na tej stronie",
    ["%1 WPM · Settings"] = "%1 sł./min · Ustawienia",
    ["Paused · tap a word to return to it"] = "Pauza · dotknij słowa, aby do niego wrócić",
    ["Tap to pause and see the context"] = "Dotknij ekranu, aby zatrzymać i zobaczyć kontekst",
    ["Rewind"] = "Cofnij", ["Next"] = "Dalej", ["Play"] = "Czytaj",
    ["Pause"] = "Pauza", ["Book"] = "Książka",
    ["E-ink comfort · groups of two"] = "Komfort na e-inku · po dwa słowa",
    ["Focus · one word"] = "Skupienie · po jednym słowie",
    ["Constant timing"] = "Stałe tempo",
    ["Reading profiles"] = "Profile czytania",
    ["Profiles keep your WPM. Adaptive pauses reduce the average speed."] =
        "Profile zachowują Twoje tempo. Dodatkowe pauzy zmniejszają średnią szybkość.",
    ["Words per group"] = "Słowa w grupie",
    ["Adaptive pacing"] = "Tempo adaptacyjne",
    ["Pause strength"] = "Długość pauz",
    ["Warm-up words"] = "Słowa na rozgrzewkę",
    ["Initial dwell (seconds)"] = "Czas na start (sekundy)",
    ["Typography"] = "Typografia", ["Text size"] = "Rozmiar tekstu",
    ["Typeface"] = "Krój pisma", ["Sans serif"] = "Bezszeryfowy",
    ["Serif"] = "Szeryfowy", ["Monospace"] = "O stałej szerokości",
    ["Focus marker"] = "Punkt skupienia", ["Underline"] = "Podkreślenie",
    ["Guide ticks"] = "Znaczniki", ["None"] = "Brak",
    ["E-ink refresh"] = "Odświeżanie e-inku", ["Refresh mode"] = "Tryb odświeżania",
    ["Fast (DU on Libra Colour)"] = "Szybki (DU na Libra Colour)",
    ["A2 · experimental, more ghosting"] = "A2 · eksperymentalny, więcej powidoków",
    ["Quality · slower"] = "Jakość · wolniejszy",
    ["Clean every N groups (0 = off)"] = "Czyszczenie co N grup (0 = wyłączone)",
    ["Clean screen now"] = "Wyczyść ekran teraz",
    ["Controls and help"] = "Sterowanie i pomoc", ["Base WPM"] = "Tempo bazowe (sł./min)",
    ["Long word · tap to read in full"] = "Długie słowo · dotknij, aby przeczytać w całości",
    ["Long word"] = "Długie słowo",
    ["Pause at punctuation, paragraphs, numbers and long words. " ..
        "Abbreviations are recognized heuristically, not by a language model."] =
        "Pauzy przy interpunkcji, akapitach, liczbach i długich słowach. " ..
        "Skróty rozpoznawane są na podstawie prostych reguł.",
    ["Layout changed. Position could not be matched safely. " ..
        "Check the context, then press Play to continue from this page."] =
        "Układ strony się zmienił. Nie udało się pewnie odtworzyć miejsca. " ..
        "Sprawdź kontekst, a następnie wybierz Czytaj, aby kontynuować od tej strony.",
    ["Tap: pause / play. While paused, tap a context word to select it.\n" ..
        "Rewind / Next: sentence navigation on this page. Book: return to normal reading.\n" ..
        "Page forward: pause / play. Page back: rewind sentence.\n" ..
        "Swipe up/down: ±10 WPM. Swipe left/right: previous/next sentence.\n" ..
        "Rotation and sleep pause playback. Settings also leave playback paused.\n" ..
        "WPM is the base rate; Speeedy word and punctuation rules determine the exposure time."] =
        "Dotknij ekranu, aby zatrzymać lub wznowić. Podczas pauzy możesz wskazać słowo.\n" ..
        "Cofnij / Dalej: zdania na bieżącej stronie. Książka: zwykłe czytanie.\n" ..
        "Przycisk następnej strony: pauza / czytanie. Poprzedniej: cofnij zdanie.\n" ..
        "Przesuń w górę/dół: ±10 sł./min. W lewo/prawo: poprzednie/następne zdanie.\n" ..
        "Obrót i uśpienie zatrzymują tekst. Wyjście z ustawień też pozostawia pauzę.\n" ..
        "Tempo jest bazowe; reguły słów i interpunkcji Speeedy wyznaczają czas ekspozycji.",
}
return function(message)
    if type(gettext) == "table" and (gettext.current_lang or ""):match("^pl") then
        return polish[message] or gettext(message)
    end
    return gettext(message)
end
