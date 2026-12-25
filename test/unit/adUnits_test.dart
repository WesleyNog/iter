import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iter/Utils/adUnits.dart';

const _demoAndroid = 'ca-app-pub-3940256099942544/9214589741';
const _demoIos = 'ca-app-pub-3940256099942544/2435281174';
const _realAndroid = 'ca-app-pub-8153139669866970/2226179713';
const _realIos = 'ca-app-pub-8153139669866970/7820399787';
const _realFipeAndroid = 'ca-app-pub-8153139669866970/6667103129';
const _realStationsAndroid = 'ca-app-pub-8153139669866970/1959274768';

void main() {
  group('o bloco real exige as DUAS travas', () {
    test('release COM a flag: real', () {
      expect(
        feedBannerUnit(
          TargetPlatform.android,
          release: true,
          realRequested: true,
        ),
        _realAndroid,
      );
      expect(
        feedBannerUnit(TargetPlatform.iOS, release: true, realRequested: true),
        _realIos,
      );
    });

    test(
      'release SEM a flag — o build do teste fechado — continua demonstração',
      () {
        // É o caso que a flag existe para cobrir: os doze testadores são
        // conhecidos do dono, e anúncio real na mão deles é tráfego inválido.
        expect(
          feedBannerUnit(
            TargetPlatform.android,
            release: true,
            realRequested: false,
          ),
          _demoAndroid,
        );
        expect(usingRealAds(release: true, realRequested: false), isFalse);
      },
    );

    test('debug COM a flag continua demonstração', () {
      // `flutter run --dart-define=ANUNCIOS_REAIS=true` no aparelho do dono
      // não pode pedir anúncio real.
      expect(
        feedBannerUnit(TargetPlatform.iOS, release: false, realRequested: true),
        _demoIos,
      );
      expect(usingRealAds(release: false, realRequested: true), isFalse);
    });

    test('debug sem a flag: demonstração', () {
      expect(
        feedBannerUnit(
          TargetPlatform.android,
          release: false,
          realRequested: false,
        ),
        _demoAndroid,
      );
    });
  });

  group('a lista de postos', () {
    test('as mesmas duas travas do feed', () {
      expect(
        stationsBannerUnit(
          TargetPlatform.android,
          release: true,
          realRequested: true,
        ),
        _realStationsAndroid,
      );
      // No iOS ainda é o bloco do feed: o app não está na App Store.
      expect(
        stationsBannerUnit(
          TargetPlatform.iOS,
          release: true,
          realRequested: true,
        ),
        _realIos,
      );
      expect(
        stationsBannerUnit(
          TargetPlatform.android,
          release: true,
          realRequested: false,
        ),
        _demoAndroid,
      );
      expect(
        stationsBannerUnit(
          TargetPlatform.iOS,
          release: false,
          realRequested: true,
        ),
        _demoIos,
      );
      expect(
        stationsBannerUnit(
          TargetPlatform.macOS,
          release: true,
          realRequested: true,
        ),
        isNull,
      );
    });
  });

  test(
    'a Tabela FIPE tem as mesmas duas travas, e bloco próprio no Android',
    () {
      String? unit(TargetPlatform p, bool release, bool real) =>
          fipeBannerUnit(p, release: release, realRequested: real);

      expect(unit(TargetPlatform.android, true, true), _realFipeAndroid);
      expect(unit(TargetPlatform.iOS, true, true), _realIos);
      expect(unit(TargetPlatform.android, true, false), _demoAndroid);
      expect(unit(TargetPlatform.iOS, false, true), _demoIos);
      expect(unit(TargetPlatform.macOS, true, true), isNull);
    },
  );

  test('plataforma sem AdMob não tem bloco', () {
    expect(
      feedBannerUnit(TargetPlatform.macOS, release: true, realRequested: true),
      isNull,
    );
    expect(
      feedBannerUnit(
        TargetPlatform.linux,
        release: false,
        realRequested: false,
      ),
      isNull,
    );
  });

  test('este teste roda sem a flag, como todo build que não é de produção', () {
    expect(kAnunciosReaisPedidos, isFalse);
  });
}
