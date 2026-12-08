import 'package:pubnub/pubnub.dart';
import 'package:pubnub/logging.dart';
import 'package:pubnub/core.dart';

// The keys come from compile-time definitions, so the sample holds no
// credentials. Pass them with `--define`, for example
// `dart run --define=PUBNUB_SUBSCRIBE_KEY=your-key example/logging.dart`.
final _subscribeKey = String.fromEnvironment('PUBNUB_SUBSCRIBE_KEY');
final _publishKey = String.fromEnvironment('PUBNUB_PUBLISH_KEY');

// This is the same example as the `example.dart` file, but shows how to enable extra logging
void main() async {
  // Create a root logger
  var logger = StreamLogger.root('root', logLevel: Level.all);

  // Subscribe to messages with a default printer
  var sub = logger.stream.listen(
      LogRecord.createPrinter(r'[$time] (${level.name}) $scope: $message'));

  var pubnub = PubNub(
      defaultKeyset: Keyset(
          subscribeKey: _subscribeKey,
          publishKey: _publishKey.isEmpty ? null : _publishKey,
          uuid: UUID('demo')));

  // Provide logging only for the parts that you are interested in.
  var _ = await provideLogger(logger, () async {
    var subscription = pubnub.subscribe(channels: {'test'});

    var message = subscription.messages.first;

    await Future.delayed(Duration(seconds: 10));

    await pubnub.publish('test', {'message': 'My message'});

    print(await message);

    await subscription.dispose();
  });

  // You can change the log level as well!
  logger.logLevel = Level.all;

  // Provide logging only for the parts that you are interested in.
  _ = await provideLogger(logger, () async {
    // Channel abstraction for easier usage
    var channel = pubnub.channel('test');

    await channel.publish({'message': 'Another message'});

    // Work with channel History API
    var history = channel.messages();
    var count = await history.count();

    print('Messages on test channel: $count');
  });

  await sub.cancel();
  await logger.dispose();
}
