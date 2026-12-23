import 'dart:ui';

/// 지도 그림(assets/jeju.png)에서 딴 해안선. 좌표는 그림의 픽셀이라
/// [jejuMapSize]로 투영한 위경도와 겹친다.
const jejuMapSize = Size(1448, 1086);

/// 본섬의 해안선
const jejuOutline = [
  Offset(1236, 492), Offset(1229, 486), Offset(1226, 471), Offset(1207, 479),
  Offset(1193, 458), Offset(1193, 449), Offset(1201, 447), Offset(1203, 434),
  Offset(1208, 431), Offset(1207, 417), Offset(1198, 414), Offset(1199, 393),
  Offset(1175, 380), Offset(1152, 381), Offset(1130, 361), Offset(1126, 334),
  Offset(1091, 331), Offset(1089, 323), Offset(1077, 317), Offset(1059, 317),
  Offset(1052, 325), Offset(1018, 319), Offset(983, 324), Offset(980, 319),
  Offset(969, 318), Offset(955, 328), Offset(946, 328), Offset(936, 314),
  Offset(924, 310), Offset(910, 316), Offset(910, 322), Offset(899, 330),
  Offset(854, 328), Offset(821, 333), Offset(818, 338), Offset(784, 333),
  Offset(780, 339), Offset(727, 339), Offset(717, 331), Offset(699, 329),
  Offset(679, 343), Offset(661, 343), Offset(643, 353), Offset(575, 359),
  Offset(570, 352), Offset(560, 351), Offset(543, 358), Offset(522, 358),
  Offset(509, 368), Offset(469, 363), Offset(462, 366), Offset(458, 384),
  Offset(444, 394), Offset(403, 398), Offset(395, 403), Offset(393, 423),
  Offset(382, 428), Offset(382, 437), Offset(356, 460), Offset(335, 462),
  Offset(321, 482), Offset(307, 485), Offset(301, 493), Offset(288, 493),
  Offset(274, 517), Offset(260, 520), Offset(248, 570), Offset(238, 578),
  Offset(238, 591), Offset(248, 623), Offset(267, 654), Offset(292, 665),
  Offset(306, 679), Offset(316, 713), Offset(326, 718), Offset(324, 736),
  Offset(329, 740), Offset(352, 739), Offset(353, 745), Offset(361, 744),
  Offset(377, 710), Offset(393, 706), Offset(404, 693), Offset(422, 692),
  Offset(425, 699), Offset(445, 701), Offset(467, 712), Offset(497, 702),
  Offset(523, 701), Offset(538, 717), Offset(572, 716), Offset(578, 736),
  Offset(587, 740), Offset(637, 739), Offset(648, 731), Offset(685, 733),
  Offset(696, 740), Offset(722, 735), Offset(737, 755), Offset(747, 755),
  Offset(751, 750), Offset(774, 747), Offset(781, 736), Offset(803, 728),
  Offset(815, 715), Offset(860, 721), Offset(912, 715), Offset(941, 717),
  Offset(976, 690), Offset(1005, 697), Offset(1045, 696), Offset(1059, 691),
  Offset(1075, 675), Offset(1074, 660), Offset(1085, 657), Offset(1107, 636),
  Offset(1117, 614), Offset(1136, 596), Offset(1168, 586), Offset(1173, 564),
  Offset(1188, 543), Offset(1208, 542), Offset(1199, 511), Offset(1208, 504),
  Offset(1209, 496), Offset(1236, 497),
];

/// 우도의 해안선
const udoOutline = [
  Offset(1268, 403), Offset(1255, 404), Offset(1240, 425), Offset(1244, 438),
  Offset(1261, 445), Offset(1268, 442), Offset(1279, 423), Offset(1279, 416),
];
