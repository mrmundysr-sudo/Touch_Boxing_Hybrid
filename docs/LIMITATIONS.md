# Known limitations

- **Never run on a physical device.** The APK is built, signed and its manifest inspected, but touch feel, frame
  rate, haptics and audio on real Android hardware are untested. Rendering was checked only through software GL
  under Xvfb (screenshots viewed), so no mobile performance figure exists.
- iOS not built.
- Touch gestures are validated by unit tests on the recognizer, not by real fingers; thresholds are provisional.
- Audio is synthesized and tested only for generation, not listened to.
- Visual polish: the knockdown count numeral overlaps the "KNOCKDOWN" banner, the falling opponent partly leaves
  the frame, trunk/leg shading is still blocky. The result/rematch screen and round-break flow were not viewed in a screenshot.
- Balance is tuned against scripted bots (skilled bot wins ~9/10; masher and turtle lose), not human players.
- Debug-signed APK only; the app icon is a placeholder.
