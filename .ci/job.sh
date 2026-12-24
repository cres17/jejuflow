set +e
mkdir -p /tmp/out
dart format --output=none lib/core/utils/daylight.dart test/core/utils/visit_fit_test.dart
flutter analyze lib test/core test/features; echo "ANALYZE=$?"
for z in Asia/Seoul UTC America/New_York; do TZ=$z flutter test --reporter expanded test/core test/features test/providers test/*.dart > /tmp/t.log 2>&1; echo "TEST $z=$?"; tail -1 /tmp/t.log; grep "\[E\]" /tmp/t.log; done
flutter test --reporter expanded test/tmp; echo "CMP=$?"
exit 0
