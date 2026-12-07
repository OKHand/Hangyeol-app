# 변경 이력 (Change log)

모든 개발 도구(Codex, VS Code Codex, Antigravity 등)가 공유하는 작업 기록입니다.
새 작업을 시작하기 전에 맨 위 항목부터 읽고, 작업을 마치면 맨 위에 항목을 추가합니다.
규칙은 [AGENTS.md](AGENTS.md)의 "Change history" 절을 따릅니다.

> 이 저장소는 Public입니다. 서버 보안 약점의 재현 방법·세부 내용은 여기에 쓰지 말고
> Private 저장소 `OKHand/Hangyeol`의 `docs/`에 기록한 뒤 문서 이름만 참조합니다.

---

## 2026-12-07 · Antigravity · 농가 찾기 검색 대기열 1단계(1·2단계 순차 큐) 및 Groq 기본 모델(openai/gpt-oss-20b) 반영

- 요청: 1차·2차 검색 실행 중에도 다른 1차·2차 검색을 대기열에 쌓아 여러 농가·단체를 차례로 조회할 수 있는 순차 대기열 1단계와 Groq 기본 모델 변경(`openai/gpt-oss-20b`)을 반영.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder_queue.dart`: `FarmFinderJobType`, `FarmFinderJobStatus`, `FarmFinderQueueItem`, `FarmFinderQueueController` 신설 (1·2단계 혼합 FIFO 순차 실행, `skipCurrent` 즉시 건너뛰기, `retryItem` 새 `jobId` 재시도, `removeItem`/`clearFinished`, 인증 만료 시 잔여 대기열 중단, `farmfinder.progress` 폴링 시 단계 펼침 유지).
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`: 중복 타이머·실행 상태를 `FarmFinderQueueController`로 통합, 실행 중에도 `1단계 대기열에 추가`/`2단계 대기열에 추가` 유지, 상단 공용 대기열 카드(`ff-queue-card`) 및 완료 항목 클릭 결과 전환 추가.
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: Groq 보조 모델 기본값·라벨·힌트를 `openai/gpt-oss-20b`로 변경.
  - `apps/flutter_shell/test/farm_finder_queue_test.dart`, `apps/flutter_shell/test/farm_finder_test.dart`: 큐 단위 테스트 6종 및 1→2단계 대기열·결과 전환 위젯 통합 테스트 추가.

## 2026-12-06 · Antigravity · 농가 찾기 시간 초과·연결 끊김 시 수집된 부분/완료 결과 자동 복구 표시

- 요청: 검색 중 시간 초과로 연결이 끊겨도 오류 화면 대신 지금까지 수집된 결과를 표시하도록 개선.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`: `_callWithResumeRetry`에서 `CONNECTION_FAILED` 발생 시 `farmfinder.progress(jobId, includeResult: true)`를 조회해 서버의 `finalResult` 또는 AI 호출 직전 저장된 `partialResult`를 자동으로 회수·표시.

## 2026-12-06 · Antigravity · 농가 찾기 실시간 서버 진행률 폴링(`farmfinder.progress`) · 재탐색 헤더 구분 · 시트 중복 저장 안내

- 요청: 검색·재탐색 진행 중인 실제 단계(꼬리물기 재검색 포함)를 실시간 표시하고 시트 저장 중복 안내 반영.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`:
    - `farmfinder.discover`/`farmfinder.trace`에 `jobId` 전달 및 1.2초 간격 `farmfinder.progress` 폴링으로 서버 실제 완료 단계(자동 축소·탭 시 확대)와 현재 실행 중인 단계(꼬리물기 재검색 쿼리 등)를 실시간 표시.
    - 1단계/2단계 및 재탐색/재추적 구분 헤더(`1단계 재탐색 진행 중…`, `2단계 재추적 진행 중…`) 적용.
    - 시트 저장 시 `duplicateWarning`이 반환되면 기존 유사 행 번호를 스낵바에 함께 표시.

## 2026-12-02 · Antigravity · 농가 찾기 실시간 꼬리물기 진행 단계 반영 및 백그라운드 전환 시 검색 유지

- 요청: 실시간 검색 과정에 꼬리물기 재검색 단계를 반영하고, 다른 앱을 켜는 등 백그라운드 전환 후 돌아와도 검색이 멈추지 않도록 개선.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`:
    - 2단계 실시간 진행을 5단계(`추적 대상·GAP → 웹·뉴스·네이버 → 본문·단서 수집 → 꼬리물기 재검색·주소 검증 → AI 교차 검증`)로 확장.
    - `WidgetsBindingObserver` + 실제 시각(`DateTime`) 기반 경과 시간 동기화 및 백그라운드 소켓 끊김 시 캐시 기반 자동 재연결(`_callWithResumeRetry`) 추가.
  - `apps/flutter_shell/lib/src/serverless/client.dart`: `farmfinder.*` 요청 타임아웃을 180초로 연장.

## 2026-12-02 · Antigravity · 농가 찾기 주소 복사·지도 바로가기 및 전화번호 복사·전화 걸기 버튼 추가

- 요청: 결과 주소·전화번호 옆에 복사 버튼, 주소 옆에 지도 앱 바로가기 버튼, 전화번호 옆에 전화 걸기 버튼 추가.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`:
    - 2단계 후보 카드 도로명·지번 주소 옆에 복사(`ff-copy-road-*`, `ff-copy-jibun-*`) 및 지도 앱 바로가기(`ff-map-road-*`, `ff-map-jibun-*`, Android `geo:` + 네이버 지도 폴백) 버튼 추가.
    - 2단계 전화번호 옆(`ff-copy-phone-*`, `ff-call-phone-*`) 및 1단계 결과 전화번호 옆에 복사·전화 걸기(`tel:`) 버튼 추가.

## 2026-12-02 · Antigravity · 농가 찾기 수동 주소 검증 다중 선택 및 장소명 추정 구분

- 요청: 주소 검색 결과 신뢰성 판단 강화 및 오류 수정 후 앱 배포.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`: 수동 주소 검증 결과가 2건 이상이면 사용자 선택 다이얼로그를 표시하고, `matchType == 'place'`(장소명 추정)는 `추정 · 75점`으로 구분.

## 2026-12-01 · Antigravity · 농가 찾기 설정에 Groq 보조 API 키 · 모델명 입력 및 진단 추가

- 요청: Gemini 한도 초과 시 보조로 사용할 Groq API 키와 모델명을 설정 화면에서 입력·진단할 수 있도록 추가.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: `Groq 보조` 상태 배지, `Groq 보조 모델` 입력(`llama-3.3-70b-versatile` 기본값), `Groq API 키` 입력/삭제 및 진단 키(`groq`) 추가.
  - `apps/flutter_shell/test/farm_finder_test.dart`: Groq 모델·키 저장 및 진단 요청 검증 추가(`flutter test --no-pub test/farm_finder_test.dart` 3/3 통과).
- 정식 버전 빌드·Google Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`48834b7`, 중단 버튼 + 1초 단위 소요 시간 + Groq 설정 포함):
  - **Android 정식 버전 (`0.2.0 · 빌드 93`, `run 46567976959`)**: `Hangyeol-android-0.2.0-93.apk` (`56,805,554` bytes, SHA-256 `1233bc80c33fb112b418775e7478c08555194c29bf2f0fce86765c80503d9550`) → https://drive.google.com/file/d/1zlgoIPs5XlH9LYDc0TpAYeXylCzTskCG/view?usp=drivesdk
  - **Windows 정식 버전 (`0.2.0 · 빌드 94`, `run 46567981019`)**: `Hangyeol-windows-0.2.0-94.zip` (`13,961,603` bytes, SHA-256 `143686051e6a4da0a0ffef1adbb8fb663556e364a130beacd0268ffbf206d1cf`) → https://drive.google.com/file/d/1nGg9DmXTD2VJmI4G2ysDr_uCPlNhh5ph/view?usp=drivesdk

## 2026-12-01 · Antigravity · 농가 찾기 검색 중단(취소) 버튼 추가 및 소요 시간 1초 단위 표기 개선

- 요청: 검색 도중 중단(취소)할 수 있는 버튼 추가 및 소요 시간 1초 미만 `0.x초` · 1초 이상 1초 단위 표기 후 배포.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`:
    - `_formatDuration`: 1초 미만 `0.1초~0.9초`, 1초 이상 정수 초(`1초`, `2초`, …)로 표기하고 표시 값이 바뀔 때만 화면 갱신.
    - `_cancelDiscover`·`_cancelTrace` 및 요청 ID 가드 추가: 1·2단계 탐색/추적 진행 중 실행 버튼 우측과 실시간 진행 카드 헤더에 `중단` 버튼을 배치해 즉시 중단 및 지연 응답 무시 처리.
- 확인: `flutter test --no-pub test/farm_finder_test.dart` 3/3 통과.

## 2026-12-01 · Antigravity · 농가 찾기 단계별 진행·접기 UI, 검색 횟수(4/6/8회), 키워드 설정 및 제목 정리

- 요청: 검색 과정을 AI 대화처럼 단계별 소요 시간과 함께 순차 표시(이전 단계 자동 축소·클릭 확대, 완료 후 접힘), `절약/심층`을 `4회/6회/8회`로 변경, 검색 키워드 설정 추가, 제목에서 `(FarmFinder)` 제거 후 검증·배포.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`:
    - 제목을 `농가 찾기`로 정리(`(FarmFinder)` 제거).
    - 1·2단계 모드를 `검색 횟수: 4회 · 6회 · 8회` 선택으로 변경(`searchCount` + 하위호환 `mode` 전달).
    - 탐색·추적 진행 중 단계별 실시간 소요 시간과 이전 단계 자동 축소/확대 UI(`_buildLiveProgressSection`) 및 완료 후 단계별 소요 시간 포함 접이식 과정 카드(`_buildTraceStepsSection`)를 결과 상단에 배치.
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: `검색 키워드 설정` 4종(1단계 기본·확장·네이버, 2단계 추적 키워드) 입력·저장 UI 추가.
  - `apps/flutter_shell/test/farm_finder_test.dart`: 제목, `4회/6회/8회` 선택 및 `searchCount` 전달, 키워드 설정 저장 검증 추가(`flutter test --no-pub test/farm_finder_test.dart` 3/3 통과).
- 정식 버전 빌드·Google Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`1e8a897`):
  - **Android 정식 버전 (`0.2.0 · 빌드 89`, `run 46562615661`)**: `Hangyeol-android-0.2.0-89.apk` (`56,789,138` bytes, SHA-256 `c1b7db89cb34a0f5008c21775939027a33fb4d3eea956982c126905d86f07c66`) → https://drive.google.com/file/d/1GYRHhCYlBXK69g_0PW5UrrmXsivlsbxo/view?usp=drivesdk
  - **Windows 정식 버전 (`0.2.0 · 빌드 90`, `run 46562615972`)**: `Hangyeol-windows-0.2.0-90.zip` (`13,960,740` bytes, SHA-256 `34189e56b5efffda1a2548c06c69abed657112c009265cb7320e7e045c1279a7`) → https://drive.google.com/file/d/1YPsf-EwCDb6T4mID9sXYSpY68PNzAkBR/view?usp=drivesdk

## 2026-12-01 · Antigravity · 농가 찾기 설정 Tavily 우선 · Serper 후순위 안내 및 정식 빌드(87/88) Drive 게시

- 요청: 웹검색 우선순위를 Tavily 우선 · Serper 후순위로 명확히 안내하고 한결 앱(Public) 빌드·배포 진행.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: Tavily(`우선 사용 · 선택`) 및 Serper(`후순위 보조 · 선택`) 입력 라벨 정리.
  - `apps/flutter_shell/test/farm_finder_test.dart`: 라벨 갱신 및 전체 위젯 테스트 검증(`flutter test --no-pub test/farm_finder_test.dart` 3/3 통과, GitHub Actions `Client development packages` 내 `flutter analyze --no-pub` + `flutter test --no-pub` 통과).
- 정식 버전 빌드 및 Google Drive 업데이트 폴더 게시 완료 (`a41b174`, `updates.publish` 앱 내 업데이트 등록 및 Apps Script `api` 서버 재배포는 미실행):
  - **Android 정식 버전 (`0.2.0 · 빌드 87`, `run 46557241824`)**: `Hangyeol-android-0.2.0-87.apk` (`56,756,326` bytes, SHA-256 `bce443a2a3e710a1f4f6daa9823d4b8e7b90b8d4bd30f70587528976017ed1ed`) → https://drive.google.com/file/d/1nFz70QP7Q0-MjdyT15k7jrhVkMfSlE4U/view?usp=drivesdk
  - **Windows 정식 버전 (`0.2.0 · 빌드 88`, `run 46557245512`)**: `Hangyeol-windows-0.2.0-88.zip` (`13,950,827` bytes, SHA-256 `d17c7cebee3453b25a9b6128e8f615587518abff881ee59e08d1ebda0871e11c`) → https://drive.google.com/file/d/1hy99y1iiEvwl7MRUx_1mj-OJhSwivyr6/view?usp=drivesdk

## 2026-12-01 · Antigravity · 농가 찾기 관리자 설정 Tavily API 키 입력·상태 배지·진단 추가

- 요청: FarmFinder 설정 화면에서 Tavily 웹 검색 API 키를 직접 입력·저장·진단할 수 있도록 UI 추가.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: `Tavily` 상태 배지, 비밀키 마스킹 입력란(`tavilyApiKey` / `clearTavily`) 및 `farmfinder.diagnose` `'tavily'` 키 진단 추가.
  - `apps/flutter_shell/test/farm_finder_test.dart`: `Tavily` 배지, 키 저장(`tvly-...`), 진단 키 전송 위젯 테스트 추가(`flutter test --no-pub test/farm_finder_test.dart` 3/3 통과).
- 배포/빌드: 코드·테스트만 `main`에 반영(앱 패키징·업로드 미실행).

## 2026-12-01 · Antigravity · 농가 찾기 관리자 설정 DuckDuckGo · SearXNG 및 gemini-4-hydrogen 기본 모델 반영

- 요청: FarmFinder 백엔드에 추가된 DuckDuckGo·SearXNG 검색과 `gemini-4-hydrogen` 기본 모델·브이월드 주소 키 안내를 관리자 설정 UI에 반영.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`:
    - 상태 배지에 `DuckDuckGo`·`SearXNG` 추가 및 진단 호출(`farmfinder.diagnose`) 키에 `'duckduckgo'`, `'searxng'` 포함.
    - `SearXNG 인스턴스 URL (선택)` 입력 및 저장본 삭제(`clearSearxng`) 지원 추가.
    - 기본 Gemini 모델 안내·폴백을 `gemini-4-hydrogen`으로 갱신하고 도로명주소 라벨에 브이월드 API 키 병기.
  - `apps/flutter_shell/test/farm_finder_test.dart`: `DuckDuckGo`/`SearXNG` 배지, `searxngUrl` 저장, 진단 키 전송 위젯 테스트 추가(`flutter test test/farm_finder_test.dart` 3/3 통과).
- 배포/빌드: 코드·테스트만 `main`에 반영(앱 패키징·업로드 미실행).

## 2026-12-01 · Antigravity · 농가 찾기(FarmFinder 1·2단계) 서버리스 탭 및 관리자 API·시트 설정 이식

- 요청: 웹·API 플랫폼(`OKHand/Hangyeol`)에 구현된 FarmFinder 1·2단계 기능을 한결씨드 온라인 앱(Flutter + Apps Script 서버리스)에 이식.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/farm_finder.dart`: `FarmFinderPage` 추가.
    - 1단계(주산지 발굴): 지역·품목·보조 키워드 입력, `절약(eco)`/`심층(deep)` 모드, 새로 조회 토글, 유형별 필터 칩, 결과 카드 내 `2단계 주소 추적` 단서 전달(절약 모드 기본) 및 `시트 저장`·출처 링크·탐색 과정(`traceSteps`) 제공.
    - 2단계(주소·연락처 추적): 단체명·농가명·대표자·단서·URL 기반 추적, 검증 상태(`확정`/`추정`/`미확인`·신뢰도 점수) 표시, 주소 수동 편집 시 `확정→추정` 전환, `도로명 재검증` 및 `시트 저장`·추적 과정 표시, `viewer` 열람 전용 차단.
  - `apps/flutter_shell/lib/src/serverless/farm_finder_settings.dart`: `FarmFinderSettingsPage` 추가 (`Gemini`·`네이버`·`Serper`·`GAP`·`도로명주소`·`구글 시트 웹훅` 설정 상태 0호출 조회, 키/시트 저장, 수동 연결 진단, 탐색 캐시 초기화).
  - `apps/flutter_shell/lib/src/serverless/app.dart`, `client.dart`: 하단 내비게이션에 `농가 찾기` 탭 및 `설정 > 관리자 설정 > 농가 찾기 API·시트 설정` 연결, `farmfinder.*` 요청 타임아웃(120초) 확장, `_SettingsPage` `Material` 래핑으로 최신 Flutter `ListTile` 검사 호환성 보완.
  - `apps/flutter_shell/lib/src/market/market_setup.dart`: `_sectionCard`를 `Material` 기반으로 통일해 `ListTile` 배경 검사 오류 방지.
  - `apps/flutter_shell/test/market_navigation_test.dart`, `apps/flutter_shell/test/farm_finder_test.dart`: 하단 6개 탭 검증 갱신 및 1→2단계 전달·수동 수정 등급 전환·재검증·시트 저장·`viewer` 차단·관리자 설정 진단 위젯 테스트 추가 (`dart analyze` 무결점 · Flutter 전체 `118/118` 통과).
- 정식 릴리스 게시 및 `updates.publish` 등록 완료 (`418c694`, `tag: online-app-20261201-b85`):
  - **Android 정식 버전 (`0.2.0 · 빌드 85`, `run 46546596597`)**: `Hangyeol-android-0.2.0-85.apk` (`56,756,326` bytes, SHA-256 `572a35a5b794ae688517f57d4376f896e8d050516de5b6aa87356b978069266d`) → https://drive.google.com/file/d/1r8gfUBX2kKdZ6UWGOZ-lqn1FSoBKbb2L/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 86`, `run 46546600621`)**: `Hangyeol-windows-0.2.0-86.zip` (`13,949,368` bytes, SHA-256 `a804271a1d054486675f9bac3ce5481671b1511c22e34ad6cdb4f254f781a3b6`) → https://drive.google.com/file/d/1q_Ne18GJ6LEg7qZ9j1cs5bGhCwDpWzar/view

## 2026-11-20 · Antigravity · ERP 6개 모드 칩 좌우 균등 정렬 및 상단 앱바 계정 줄·우측 액션 버튼 정렬

- 요청:
  1. ERP 조회의 `입고`, `출고`, `통합`, `요약`, `집계`, `재고` 6개 탭을 좌우 정렬(`spaceBetween`)로 배치하되, 화면을 축소해 한 줄에 다 들어가지 않을 때는 자연스럽게 다음 줄로 넘어가도록 구성.
  2. 상단 앱바의 `한결씨드 온라인`과 `이메일 · 권한` 문구 사이 간격을 좁히고, 우측 `새로고침`·`로그아웃` 버튼이 `최초 관리자`가 있는 높이에 맞춰 정렬되도록 조정.
- 변경:
  - `apps/flutter_shell/lib/src/demo/demo_erp_page.dart`: 6개 모드 칩 `Wrap`을 `SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 4, runSpacing: 6, ...))`로 감싸 좌우 양끝 정렬과 화면 축소 시 자동 줄바꿈을 동시에 지원.
  - `apps/flutter_shell/lib/src/serverless/app.dart`: 별도 하단 배너로 분리되어 있던 `이메일 · 권한` 줄을 `AppBar.title` 내부 `Column`(`SizedBox(height: 1)`)으로 통합해 `한결씨드 온라인` 바로 아래에 밀착 배치하고, 우측 `새로고침`·`로그아웃` 아이콘 버튼에 상단 오프셋(`padding: EdgeInsets.only(top: 16, right: 4)`)을 주어 `이메일 · 권한` 줄과 같은 수평선 높이에 정렬.
  - `apps/flutter_shell/test/erp_interaction_test.dart`, `apps/flutter_shell/test/company_connections_test.dart`: 360px 좌우 균등 정렬(`left: 12`, `right: 348`) 및 290px 축소 화면 자동 줄바꿈, 상단 앱바 타이틀-계정 줄 밀착 및 새로고침 버튼 수직 정렬 테스트 추가 (`dart analyze` 무결점 · Flutter 전체 115건 통과).
  - 정식 릴리스 게시 및 `updates.publish` 등록 완료 (`tag: online-app-20261120-b83`):
    - Android `0.2.0 · 빌드 83` (`run 44672890838`, `Hangyeol-android-0.2.0-83.apk`, SHA-256 `df3435b900423530d8333b20849537935442169273a65efcd38edfcb6af79d85`) → https://drive.google.com/file/d/1Cj55GLVnNcrwEKftrFGa3zwCeNgmiAE-/view
    - Windows `0.2.0 · 빌드 84` (`run 44672899950`, `Hangyeol-windows-0.2.0-84.zip`, SHA-256 `333aebbeb9fe4f1aa7a46e29beb23cee24221dd099de4171a56ac183af8d6eea`) → https://drive.google.com/file/d/1-vvLl0vmx3PsJYqdy8WznY6EOtkWZEYX/view

## 2026-11-20 · Antigravity · 안드로이드 기본 화면 ERP 6개 모드 칩 한 줄 배치 · 사진 상세 편집 버튼 상시 복원 · 전체 화면 하단 SafeArea 및 여유 공백 적용

- 요청:
  1. 안드로이드 기본 화면(360dp)에서 ERP 조회의 `입고`~`재고` 6개 탭 칩이 두 줄로 넘어가지 않고 한 줄에 표시되도록 조정.
  2. 사진 상세 화면에서 다른 계정/Discord 수집 사진을 직원(`member`) 계정으로 열었을 때도 `사진 크게 보기` 옆의 편집 아이콘 버튼(`photo-detail-edit`)이 항상 표시되도록 복원.
  3. 전반적인 기존 기능 누락 여부 전수 점검.
  4. 윈도우·안드로이드 모든 환경 공통으로 상세 화면·입력 폼·목록 하단에 `SafeArea` 및 넉넉한 하단 여백을 부여해 안드로이드 하단 시스템 내비게이션 바 겹침 방지 및 사용감 안정성 향상.
- 변경:
  - `apps/flutter_shell/lib/src/ui/hangyeol_theme.dart`, `apps/flutter_shell/lib/src/demo/demo_erp_page.dart`: `hangyeolChoicePill`에 컴팩트 패딩·밀도 옵션을 추가하고 ERP 모드 칩 간격(`spacing: 4`)과 패딩을 조정해 360px 안드로이드 기본 화면에서도 6개 칩이 모두 첫 줄에 들어가도록 개선. ERP 조회 화면 하단에 `180px` 여유 공백과 자동완성 드롭다운 하단 여백을 부여해 `판매품종명`·`원품종명` 추천어 팝업이 하단 바와 겹치지 않도록 개선.
  - `apps/flutter_shell/lib/src/serverless/photos.dart`, `photo_bulk_edit.dart`, `photo_library.dart`, `app.dart`, `company_connections.dart`, `news_discord_settings.dart`, `app_updates.dart`, `industry_news.dart`, `market_prices.dart`, `market_setup.dart`, `demo_photos.dart`: `OnlinePhotosPage._view`에서 `PhotoDetailPage`의 `canEdit`을 `widget.canCreate`로 전달해 `[다운로드] [사진 크게 보기] [사진 정보 수정]` 3개 아이콘 버튼이 모두 표시되도록 복원하고, 모든 서브 화면(`사진 N장 공통 정보` 폼, `사진 일괄 편집`, `사진 정리·Discord 수집`, `직원·권한 관리`, `사진 상세` 등)에 `SafeArea` 및 하단 `48px` 여유 패딩을 공통 적용.
  - `apps/flutter_shell/test/erp_interaction_test.dart`, `apps/flutter_shell/test/photo_detail_test.dart`: 360px 화면 6개 ERP 모드 칩 단일 행 배치 및 사진 상세 상단 바 3개 아이콘 순서(`[다운로드] < [크게 보기] < [편집]`) 검증 추가 (`dart analyze` 무결점 · Flutter 전체 115건 통과).
  - 정식 릴리스 게시 및 `updates.publish` 등록 완료 (`tag: online-app-20261120-b81`):
    - Android `0.2.0 · 빌드 81` (`run 44669621132`, `Hangyeol-android-0.2.0-81.apk`, SHA-256 `335e30edac3b2b43ec81ec294d6c5c710220ebed188dabd424f4b4283ba566fb`) → https://drive.google.com/file/d/1Wlnp8PW6crN7icl_ueLl8nlomTDot-SD/view
    - Windows `0.2.0 · 빌드 82` (`run 44669630881`, `Hangyeol-windows-0.2.0-82.zip`, SHA-256 `bf2aa714db0c6bd2f84ef1ddc29c9c36f8aa7b83449f6375fe3a2f152eb78ce9`) → https://drive.google.com/file/d/190xbaE8Kgkg7AZC8ZxvjJbzyagK8vdfK/view

## 2026-11-20 · Antigravity · ERP 조회 상단 액션바 이동 · 사진 상세 기기 다운로드 · 썸네일 경량화 · 농산물 시세 시인성 개선

- 요청:
  1. ERP 조회의 `초기화`, `조회 확인` 버튼을 `추천어 갱신` 옆 상단 액션 영역으로 자연스럽게 이동.
  2. 작황 사진 상세 화면의 `사진 크게 보기` 버튼 왼쪽에 아이콘 전용 다운로드 버튼을 추가하고 기기 저장 기능 연결.
  3. 작황 사진 썸네일 파일 용량 대폭 축소.
  4. 농산물 시세 화면의 칩·품목 코드 버튼·입력창 배경과 글자 대비를 높여 시인성 개선.
- 변경:
  - `apps/flutter_shell/lib/src/demo/demo_erp_page.dart`: `추천어 갱신`, `초기화`, `조회 확인` 버튼을 모드 선택 칩 바로 아래 상단 액션 행으로 통합 배치.
  - `apps/flutter_shell/lib/src/serverless/photos.dart`, `apps/flutter_shell/android/app/src/main/kotlin/com/hangyeolseed/hangyeol_platform/MainActivity.kt`, `apps/flutter_shell/test/photo_detail_test.dart`: `PhotoDetailPage` 상단 바 `사진 크게 보기` 왼쪽에 아이콘 전용 다운로드 버튼(`photo-detail-download`)을 추가하고 Windows(저장 위치 대화상자/Downloads)·Android(`MediaStore` `Pictures/HangyeolSeed`) 기기 저장 구현 및 테스트 추가.
  - `apps/flutter_shell/lib/src/serverless/photo_store.dart`, `apps/flutter_shell/test/photo_batch_store_test.dart`: 썸네일 최대 해상도를 `240px` → `120px`(`cacheWidth: 120`)로 줄이고 5비트 RGB 채널 양자화 PNG 압축 및 `64KB` 상한을 적용해 용량 대폭 절감.
  - `apps/flutter_shell/lib/src/ui/hangyeol_theme.dart`, `apps/flutter_shell/lib/src/market/market_prices.dart`, `apps/flutter_shell/lib/src/market/market_setup.dart`: 텍스트·칩·입력창 대비를 높이고(`#141E18` 진한 텍스트, `#E8EFEB` 미선택 칩 배경 + `#C9D7CF` 테두리), Material 3 `ActionChip` 글자색이 흐려지던 문제를 해결해 부류·품종 코드 선택 칩과 대시보드 시인성 개선 (`dart analyze` 무결점 · Flutter 전체 114건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`f3e90da`, `tag: online-app-20261120-b77`):
  - **Android 정식 버전 (`0.2.0 · 빌드 77`, `run 44665368817`)**: `Hangyeol-android-0.2.0-77.apk` (`56,509,802` bytes, SHA-256 `fffa5ad5c50046398f065e89dd423b386f66fbfa96f3c72d1bc63d186bd85448`) → https://drive.google.com/file/d/1h5EAsZSZe48Es1T5c9F6NgtCdvJlIU5R/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 78`, `run 44665372977`)**: `Hangyeol-windows-0.2.0-78.zip` (`13,899,973` bytes, SHA-256 `2a0a3b6bcbe5915b233da2bc8ce9c3ce627e5652265cfc22acd2fc8ce936b159`) → https://drive.google.com/file/d/1Apb_ECDN6z1I7UgbPJtTXtfXV2i-dymK/view

## 2026-11-20 · Antigravity · 기존 녹색 색감 유지 · 카카오톡 스타일 플랫 UI 전면 개편 (기능 변경 없음)

- 요청: 앱의 기존 기능·권한·서버 연동은 전혀 변경하지 않고, 기존 한결씨드 녹색 색감(`#1E6247`)을 유지하면서 전체 UI를 카카오톡과 유사한 순백 캔버스·플랫 목록·캡슐형 탭 감성으로 개편.
- 변경:
  - `apps/flutter_shell/lib/src/ui/hangyeol_theme.dart`: 순백 캔버스(`#FFFFFF`), 그림자/틴트 없는 AppBar, 선택 강조 배경 없는 플랫 하단 `NavigationBar`, 캡슐형 필터 칩(`hangyeolChoicePill`), 테두리 없는 연회색(`#F4F6F5`) 채움 입력창, 가는 구분선(`#EEF1EF`) 공통 테마 신설.
  - `apps/flutter_shell/lib/src/serverless/app.dart`, `apps/flutter_shell/lib/src/demo/demo_app.dart`: 공통 테마 적용, 상단 계정 바·하단 내비게이션 바 가는 구분선 정리, 설정 화면을 프로필 헤더(아바타·아웃라인 역할 배지)+연회색 섹션 띠+가는 구분선 풀폭 메뉴 행 구조로 재구성(위젯 키·메뉴 동작·권한 분기 동일), 직원 목록 플랫 리스트 적용.
  - `apps/flutter_shell/lib/src/demo/demo_erp_page.dart`, `apps/flutter_shell/lib/src/demo/erp_report_view.dart`: ERP 조회 화면의 외곽 카드 제거 및 순백 플랫 폼·캡슐형 모드 칩·연회색 조건 배너 적용.
  - `apps/flutter_shell/lib/src/serverless/photos.dart`, `apps/flutter_shell/lib/src/serverless/industry_news.dart`: 작황 사진·업계 뉴스 카드 외곽을 제거하고 가는 구분선 기반 플랫 리스트(`58×58` 둥근 사각 썸네일, 캡슐 배지, 우측 시각 정렬)로 개편.
  - `apps/flutter_shell/lib/src/market/market_prices.dart`, `apps/flutter_shell/lib/src/market/market_setup.dart`: 시세·시세 설정 화면 순백 배경·캡슐형 품목 칩·플랫 요약 패널 및 구분선 경락가 목록 적용 (`dart analyze` 무결점 · Flutter 전체 113건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`d81a085`, `tag: online-app-20261120-b75`):
  - **Android 정식 버전 (`0.2.0 · 빌드 75`, `run 44662154529`)**: `Hangyeol-android-0.2.0-75.apk` (`56,280,426` bytes, SHA-256 `6d1a1fac78af629d65c561ae3b136d5b87f40419b20f32b57baaa1af059d27ba`) → https://drive.google.com/file/d/1a0mxHDJndwH3ij-jEgOKmJHdNl7cqbel/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 76`, `run 44662158737`)**: `Hangyeol-windows-0.2.0-76.zip` (`13,885,260` bytes, SHA-256 `799321cced020959a561e2d8cb8c97fd62744233a7e3217ab38cae8d517d36dc`) → https://drive.google.com/file/d/1pqox6C8S8-NQYwmq4zNvs_R50Lf89WkV/view

## 2026-11-20 · Antigravity · ERP·농산물 시세 안내 문구 정리, 설정 화면 UI 개편 및 전반적 여백 축소

- 요청: 기능 변경 없이 ERP·농산물 시세 화면의 불필요한 설명·면책 문구를 제거하고, 설정 화면 UI를 보기 좋게 개편하며, 앱 전반의 간격·패딩을 약간 좁혀 시인성 개선.
- 변경:
  - `apps/flutter_shell/lib/src/demo/demo_erp_page.dart`, `apps/flutter_shell/lib/src/demo/erp_report_view.dart`: ERP 입력·재고·결과 헤더의 비핵심 안내 문구(`회사 원장 · 인증된 직원만 조회`, 쉼표/부분 검색 안내, 재고조사 기초값 설명, 열/행 조작 안내, 온라인 결과 `· 회사 자료` 문구)를 제거하고 카드·필드·버튼·헤더 간격을 축소.
  - `apps/flutter_shell/lib/src/market/market_prices.dart`: 시세 화면 상·하단 비핵심 안내 문구(`일부 거래만 조회했습니다...`, 단가 기준/유통·가격 일반 안내 등)를 제거하고(개별 시세의 `(제공가격)`, `등급 미제공`, `(단위 미확인)` 및 빈 목록 안내 유지), 대시보드·차트·시세 카드 여백을 축소.
  - `apps/flutter_shell/lib/src/serverless/app.dart`: 기존 기능·위젯 키·권한 분기는 유지한 채 설정 화면을 계정 요약 카드(아바타·권한 배지)와 그룹형 라운드 메뉴 카드(`앱 · 기기 관리`, `관리자 설정`, 아이콘 배지)로 재구성하고, 비관리자 안내 문구 제거 및 상단 계정 바·하단 내비게이션 바(`height: 64`) 간격 정돈.
  - `apps/flutter_shell/lib/src/serverless/industry_news.dart`, `apps/flutter_shell/lib/src/market/market_setup.dart`: 헤더·검색·카드 패딩 및 요소 간 여백 축소.
  - `apps/flutter_shell/test/industry_news_test.dart`: 디스크 캐시 `flush: true` 실 I/O 완료 대기 안정화(`dart analyze` 무결점 · Flutter 전체 113건 2회 포함 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`e957bce`, `tag: online-app-20261120-b73`):
  - **Android 정식 버전 (`0.2.0 · 빌드 73`, `run 44658659495`)**: `Hangyeol-android-0.2.0-73.apk` (`56,263,790` bytes, SHA-256 `e60592dd8f39e60379b6027a2fede28b4f335dbef711d66496c0a9d92137d271`) → https://drive.google.com/file/d/1UhI-Qqoq1JSj0HBKKqDkhJTOx8b4PMWR/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 74`, `run 44658664176`)**: `Hangyeol-windows-0.2.0-74.zip` (`13,880,087` bytes, SHA-256 `2a46893728450dc28cd59543ce1d9c7a50817f75e89a4140b9089dd5fa0abe60`) → https://drive.google.com/file/d/1CwIq-sDzhiqoe8GClGROOT_SOmFqnwb3/view

## 2026-11-20 · Antigravity · 농산물 시세 설정 화면 카드형 UI 개편 및 초기 개발용 토마토 분류 더미 제거

- 요청: 기능 변경 없이 농산물 시세 설정 화면을 보기 좋게 정돈하고, 하단 초기 개발 과정의 찰토마토·대추방울토마토 분류 연결 더미 UI 제거.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_setup.dart`:
    - `기본 조회 조건` / `화면 및 차트 표시` / `상단 빠른 선택 품목` / `관리자 · 서버 사전 준비` 4개 흰색 라운드 카드로 섹션을 구조화하고, 넓은 화면에서는 시장·품목 선택 필드를 2열로 배치하며 하단 고정 저장 버튼(`시세 설정 저장 및 적용`)을 적용.
    - 초기 개발용 `찰토마토`·`대추방울토마토` 코드 탐색·연결 더미 위젯 및 `uuid` 의존 사용부 제거.
  - `apps/flutter_shell/test/market_setup_test.dart`: 섹션 렌더링·관리자 사전 준비 스위치·일반 사용자 뷰·더미 UI 미노출 검증 추가(`dart analyze` 무결점 · Flutter 전체 113건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`3ebe96e`, `tag: online-app-20261120-b69`):
  - **Android 정식 버전 (`0.2.0 · 빌드 69`, `run 44654220952`)**: `Hangyeol-android-0.2.0-69.apk` (`56,263,830` bytes, SHA-256 `20873e1b0b6ca5e9efc5586f195e25654da5b81251acc21d2352121f39897015`) → https://drive.google.com/file/d/1Fkq890LURUb84n2dv05X-RslOefN-PE1/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 70`, `run 44654224525`)**: `Hangyeol-windows-0.2.0-70.zip` (`13,879,650` bytes, SHA-256 `2e9a26c28fd03470e58aaa9aa4a9bbb55ff24a6d6b9c18ecc131461c9cf17433`) → https://drive.google.com/file/d/1QCylm7e31D1L94prWv2DwmsMA8FCFY9M/view

## 2026-11-20 · Antigravity · 농산물 시세 하루 1회 캐싱 · 백그라운드 품목 사전 준비 · 평균시세/차트 병렬 우선 로딩

- 요청: 시세 화면을 열 때마다 다시 로딩하지 않고 하루 한 번 미리 읽어온 자료로 바로 볼 수 있도록 하며, 상단 평균시세와 일별/월별 추이 차트를 병렬로 먼저 표시한 뒤 개별 경락가 항목을 차례로 불러오도록 개선.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_prices.dart`, `app.dart`:
    - `marketDailyCycleKey` 및 계정별 영구 로컬 캐시 도입: 매일 오전 8시(KST) 이후 첫 조회 시세(과거 거래일은 영구 보관)를 디스크·메모리에 저장하고, 재오픈·품목 전환 시 추가 서버 호출 없이 `저장본 표시 (매일 08시 갱신)`으로 즉시 표시.
    - 초기 로딩 이후 표시 중인 다른 작물 시세를 백그라운드에서 순차적으로 미리 캐싱(`_startBackgroundPrefetch`)해 품목 탭 전환 시 대기 없이 바로 조회.
    - 상단 평균시세(`summaryOnly: true`)와 일별·월별 추이 차트를 동시에 시작해 상단 평균시세·차트를 먼저 표시한 뒤, 개별 경락가 항목을 30건(`chunkSize: 30`) 단위로 이어서 로딩.
  - `apps/flutter_shell/lib/src/market/market_setup.dart`: 관리자용 `매일 오전 8시 서버 시세 사전 준비`(`market.warm`) 스케줄 스위치 추가.
  - `apps/flutter_shell/test/market_prices_test.dart`, `market_setup_test.dart`: 일일 주기(08:00 KST), 병렬 단계 로딩·스트리밍·캐시 재사용·백그라운드 사전 로딩·사전 준비 스위치 테스트 추가(`dart analyze` 무결점 · Flutter 전체 112건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`4d545a9`, `tag: online-app-20261120-b67`):
  - **Android 정식 버전 (`0.2.0 · 빌드 67`, `run 44651974138`)**: `Hangyeol-android-0.2.0-67.apk` (`56,279,778` bytes, SHA-256 `b9d58f9b5f46ee9e7557bffc1509a3988a71e6485f9f5022d4beb78fe713d2e2`) → https://drive.google.com/file/d/1nWM8O7Tmefe208xv-OMaA35XzPr7MdPE/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 68`, `run 44651977448`)**: `Hangyeol-windows-0.2.0-68.zip` (`13,885,416` bytes, SHA-256 `617193b6f91646f8ff0193dc65f1684cf0c2b47e217df5a26bc25397a40a4da1`) → https://drive.google.com/file/d/1OsJ_S_E92J0XphCqNni6ck__n3Fk978W/view

## 2026-11-20 · Antigravity · 업계 뉴스 하루 1회 갱신 로컬 캐시 · 종합 기사 통합 · 주간 Discord 최대 10건 제한

- 요청: 중복 보도(`손실보상`/`손실보장` 등)는 종합 기사 위주로 합쳐서 보고, 앱을 열 때마다 매번 서버에서 다시 불러오지 않고 하루 한 번 갱신된 캐시를 재사용하며, 주간 Discord 브리핑은 중요 기사 최대 10건만 수신.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/industry_news.dart`, `app.dart`:
    - `newsDailyCycleKey` 및 계정별 영구 로컬 캐시(`getApplicationDocumentsDirectory`) 도입: 매일 오전 7시 30분(KST) 이후 첫 조회분만 서버에서 가져와 디스크에 저장하고, 같은 날 재오픈 시 추가 서버 호출 없이 `저장본 표시`로 즉시 표시.
    - `관련 없음` 피드백 시 로컬 디스크 캐시에서도 즉시 제외하여 재실행 시 복원되지 않도록 개선, 수동 새로고침 버튼(`refresh: true`) 시 강제 재조회 및 갱신.
  - `apps/flutter_shell/lib/src/serverless/news_discord_settings.dart`: 주간 월요일 10시 자동 발송 안내 문구에 `최대 10건` 기준 반영.
  - `apps/flutter_shell/test/industry_news_test.dart`: 일일 주기 경계(07:30 KST), 동일 주기 무호출 재오픈, 제외 영구 유지, 수동 새로고침 및 다음 날 자동 재조회 테스트 추가(`dart analyze` 무결점 · Flutter 전체 109건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`d58e4ee`, `tag: online-app-20261120-b65`):
  - **Android 정식 버전 (`0.2.0 · 빌드 65`, `run 44647768004`)**: `Hangyeol-android-0.2.0-65.apk` (`56,066,786` bytes, SHA-256 `4c4eb62e9b3fcf47e7b2aff2851f528a005dcf3fdc89d0905e16503ca04d3c18`) → https://drive.google.com/file/d/1Iq_Zuu1KzqcUXp0esA5ZAoSxb2bMjIsz/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 66`, `run 44647773100`)**: `Hangyeol-windows-0.2.0-66.zip` (`13,856,804` bytes, SHA-256 `39f8f449f2ed4534780952fe941903be5c72d8e9f58218296b549ec3a3ff8fbb`) → https://drive.google.com/file/d/1NYxzIHPZgez3-8GnASfeJ63LNiq9tMdc/view

## 2026-11-17 · Antigravity · 하단 `업계 뉴스` 탭 추가 및 `설정` 내 주간(월요일 10시) Discord 웹훅 설정 구현

- 요청: 하단 내비게이션에 `업계 뉴스` 탭을 추가하고, 관리자가 `설정` 탭에서 Discord 웹훅을 입력해 매주 월요일 오전 10시(KST) 주간 뉴스를 일괄 발송할 수 있게 구성(AI 요약은 추후 활성화).
- 변경:
  - `apps/flutter_shell/lib/src/serverless/app.dart`: 하단 5탭(`ERP`, `작황 사진`, `농산물 시세`, `업계 뉴스`, `설정`) 구성 및 관리자 설정 메뉴 `업계 뉴스 Discord 알림` 추가.
  - `apps/flutter_shell/lib/src/serverless/industry_news.dart`: `IndustryNewsPage` 구현(5개 트랙 필터, 검색, 작물 태그, 유사보도 펼치기, 외부 원문 열기, `관련 없음` 피드백 제외).
  - `apps/flutter_shell/lib/src/serverless/news_discord_settings.dart`: `NewsDiscordSettingsPage` 구현(웹훅 입력·해제, 매주 월요일 오전 10시 자동 발송 스위치, 즉시 시험 발송, 관리대장 시트 열기).
  - `apps/flutter_shell/test/industry_news_test.dart`, `market_navigation_test.dart`, `company_connections_test.dart`: 위젯 테스트 추가·갱신(전체 107건 통과).
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`bdf5d40`):
  - **Android 정식 버전 (`0.2.0 · 빌드 63`, `run 43999508143`)**: `Hangyeol-android-0.2.0-63.apk` (`56,066,786` bytes, SHA-256 `ef1b27f76ae761b88387a280c7d60af34d240bdc2262c4d505b10a9e42ad26c3`) → https://drive.google.com/file/d/1sxjxHb_V9kXpOPSsyjwBaoV5QWZAP2iX/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 64`, `run 43999512044`)**: `Hangyeol-windows-0.2.0-64.zip` (`13,853,669` bytes, SHA-256 `4d13992a138aeb09b8131dff5f362cf70d7f99681eb9fef016c54bd7293ecd16`) → https://drive.google.com/file/d/12dUFMtaoOiQ2oq-iSSREvegonnDvm9cB/view

## 2026-11-16 · Antigravity · KAMIS 3번 API (`monthlySalesList`) 기반 월별 시세 추이 그래프 추가 (`1kg` 환산)

- 요청: 일별 시세 추이 그래프 바로 아래에 KAMIS 월별 시세 추이 그래프를 함께 표시.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_prices.dart`:
    - `_loadProgressive`에서 일별 추이 배치 및 추가 거래 내역과 병렬로 `monthlyTrend: true` 백그라운드 조회.
    - `_monthlyTrendSection`(`market-monthly-trend-chart`) 추가: 일별 그래프 아래에 최근 12개월 월평균 도매 시세 꺾은선 그래프와 지역·품목·실제 단위(`원/kg`, 백다다기는 `원/50개`)·최저/최고 범위 표시.
    - `_MarketTrendPainter`에 선·격자 색상 파라미터를 추가해 일별(파랑) / 월별(그린) 차트가 페인터를 공유.
  - `apps/flutter_shell/lib/src/market/market_setup.dart`:
    - `MarketPreferences.showMonthlyTrend` 및 설정 화면 스위치(`market-pref-monthly-trend`) 추가.
- 확인: 로컬 `dart analyze` 무결점 및 Flutter 전체 테스트 105건 모두 통과.
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`fbeec73`):
  - **Android 정식 버전 (`0.2.0 · 빌드 61`, `run 43836225291`)**: `Hangyeol-android-0.2.0-61.apk` (`55,968,042` bytes, SHA-256 `7e5f9b8411b387e90739536b557d5bccbb0157047c1dc1b6298cc505aa1b4b4d`) → https://drive.google.com/file/d/1QL44TDGkzCyijdt2qNDCwHeXyWHVjEF7/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 62`, `run 43836230203`)**: `Hangyeol-windows-0.2.0-62.zip` (`13,837,158` bytes, SHA-256 `f866903dfa3be06413880e9af38de764fb6925f0289f08a5251e5c6f5f4a6f8a`) → https://drive.google.com/file/d/1MQaw1-bswz5F_CscwN1y0rJHGCNnEWK3/view

## 2026-11-16 · Antigravity · 농산물 시세 설정 개편·실제 시세 단일화·11개 품목 순서 개편 및 잎 모양 앱·프로그램 아이콘 적용

- 요청:
  1. 농산물 시세 설정 화면을 실용적인 시세 설정(기본 도매시장, 첫 시작 품목, 추이 그래프 기간 7/14/21일, 대표 단가 기준 `원/kg` vs 상자 단가, 등급별 평균가 자동 펼치기, 상단 빠른 선택 품목 표시 관리 + 관리자 서버 API 코드 연결)으로 개편.
  2. 실제 시세만 조회하므로 `실제 시세` / `예시 자료 보기` 전환 버튼 및 가상 가격 배너 제거.
  3. 품목 탭 순서를 `일반토마토, 찰토마토, 대추방울, 파프리카, 가지, 홍고추, 풋고추, 백다다기, 양파, 양배추, 브로콜리` 11개로 개편.
  4. 어플(Android) 및 프로그램(Windows) 아이콘을 잎 모양 아이콘으로 변경.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_setup.dart`, `market_prices.dart`:
    - `MarketPreferences` 및 새 설정 화면(`MarketSetupPage`) 구현, 모든 사용자에게 시세 설정 버튼(`market-open-setup`) 제공.
    - 온라인 시세 화면에서 `실제 시세` / `예시 자료 보기` 토글 제거.
    - `marketOrderedProducts` 11개 품목 순서(`일반토마토` → `브로콜리`) 적용.
  - `apps/flutter_shell/tool/native/icons/**`, `tool/bootstrap.sh`, `tool/bootstrap.ps1`, `lib/src/serverless/app.dart`, `apps/web/index.html`:
    - 한결씨드 그린(`#1E6247`) 바탕의 잎 모양 런처 아이콘(`ic_launcher.png` mdpi~xxxhdpi, Android 8+ 어댑티브 벡터 아이콘 `ic_launcher.xml`, Windows 다중 해상도 `app_icon.ico`, 웹 SVG 파비콘, 앱 상단 바 리프 아이콘) 생성 및 빌드 부트스트랩 자동 복사 구성.
- 확인: 로컬 `dart analyze` 무결점 및 Flutter 전체 테스트 104건 모두 통과.
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료 (`195e565`):
  - **Android 정식 버전 (`0.2.0 · 빌드 59`, `run 43829063685`)**: `Hangyeol-android-0.2.0-59.apk` (`55,951,658` bytes, SHA-256 `b02ffd623b53d79f06e047acfa4a5b5f1e6eb3564eb87b2d4e84b0e4493e7ab5`) → https://drive.google.com/file/d/1Ngijr_rmHGhcuL16cFZVl5fG21lTqXJB/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 60`, `run 43829069527`)**: `Hangyeol-windows-0.2.0-60.zip` (`13,833,081` bytes, SHA-256 `c68e86751101252bf227057b8f6e20e93a37b66917288fc5626afbf54882f811`) → https://drive.google.com/file/d/1jO9-vhcU-qeiWx0PJYIhDA5ykuVkG75u/view

## 2026-11-16 · Antigravity · 정식 버전(0.2.0) 전환 완료 — 고정 Android 서명 Release 빌드 · Google Drive 게시 · 앱 내 업데이트 등록

- 요청: 테스트(개발) 버전을 정식 버전으로 전환 및 정산 가격 정보 API(`653_1`)의 등급별 가격 반영 확인.
- 변경:
  - `.github/workflows/client-packages.yml`, `RELEASE-STATUS.md`:
    - 비공개 Google Drive 보관소의 고정 Android 서명키(인증서 지문 `84fc6fb9...`)를 복원·검증하여 Release 서명 적용 및 `apksigner`·`aapt` 검증 단계 활성화.
    - `APP_VERSION=0.2.0` 및 증가하는 빌드 번호(`APP_BUILD_NUMBER`)를 Android·Windows 정식 빌드에 주입.
- 정식 버전 빌드·Drive 게시·앱 내 업데이트(`updates.publish`) 등록 완료:
  - **Android 정식 버전 (`0.2.0 · 빌드 56`, `run 43822471247`)**: `Hangyeol-android-0.2.0-56.apk` (`55,911,590` bytes, SHA-256 `8cd85ce21a3cc5360673abeda697d5c8b0b9f898920c3900410ba7d9eb28cf80`) → https://drive.google.com/file/d/1fMxFg8PrdSMHRletonQG0DZ1_QGoYyud/view
  - **Windows 정식 버전 (`0.2.0 · 빌드 58`, `run 43823680741`)**: `Hangyeol-windows-0.2.0-58.zip` (`13,815,981` bytes, SHA-256 `12af6b89d021ca0a9ba1e857ca004916e5e417e7da543c51215ff4173db5e92e`) → https://drive.google.com/file/d/10bDNmmfVk7O5sVIyFGAnTCo2is2PFqeB/view

## 2026-11-16 · Antigravity · 농산물 시세 점진적 로딩(선표시·후갱신) 및 전 품목 최근 2주(14일) 일별 시세 추이 그래프 적용

- 요청:
  1. 시세 조회 시 먼저 도착한 당일 첫 페이지 데이터를 즉시 보여주고, 추가 거래 내역과 2주치 그래프 데이터는 완료될 때마다 실시간으로 화면에 반영.
  2. 모든 품목에서 최근 2주(14일) 일별 시세 추이 그래프가 표시되도록 개선.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_prices.dart`:
    - 1페이지(100건) 수신 즉시 로딩바를 해제하고 요약 카드·거래 내역을 먼저 표시.
    - 백그라운드 `_loadProgressive`에서 최근 14일(`D-13`..`D-1`)을 3개 배치로 나누어 병렬 조회하고, 배치가 완료될 때마다 그래프 점·선을 실시간 추가(`2주 추이 불러오는 중… (n/3)` 진행 표시 포함) 및 추가 거래 페이지(`page 2, 3`) 점진적 병합.
- 확인: 로컬 `dart analyze` 무결점 및 시세 위젯 테스트 7건 모두 통과.
- 빌드 및 Google Drive 업로드 (`6155850`):
  - Android (`run 43819310788`, 성공): `Hangyeol-android-online-DEVELOPMENT-NOT-UPDATE-20261116-run43819310788-6155850.apk` (152,094,768 bytes, SHA-256 `d84d8efaf54e21a9ea9bf0edb00117a2c931710d33a2125443dfabebb1e444a2`) → https://drive.google.com/file/d/1yu4ZvUyL8Y0omTMJLpXD-kk5rUF6x608/view
  - Windows (`run 43819314283`, 성공): `Hangyeol-windows-online-development-20261116-run43819314283-6155850.zip` (13,815,952 bytes, SHA-256 `898726338fb994243b845fab77a34c971f212702ff159d5f5cdcbdb236d2814d`) → https://drive.google.com/file/d/1CD9-CphZUFhQOlguFLERMGDIr9fxq6MC/view

## 2026-11-16 · Antigravity · 농산물 경매 시세 요약 대시보드·일별 시세 추이 꺾은선 그래프·도매시장 선택 업그레이드

- 요청: 참고 화면(시세/정보 대시보드) 스타일의 `평균가격(원/kg)`·`거래량(kg)` 요약 카드, `등급별·규격별 평균가` 펼침 보기, `일별 시세 추이` 꺾은선 그래프, 공영도매시장 선택(`Grid_20240625000000000661_1`) 및 정산정보(`Grid_20240625000000000653_1`) 연동 반영.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_prices.dart`:
    - `평균가격`(`원/kg`) · `거래량`(`kg`) 2열 요약 카드(`market-avg-price-card`, `market-total-volume-card`) 추가.
    - `등급별·규격별 평균가` 아코디언(`market-grade-breakdown`) 추가.
    - `일별 시세 추이` 꺾은선 그래프(`market-trend-chart`, `_MarketTrendPainter` CustomPainter) 추가.
    - 공영도매시장 선택 칩(서울가락·서울강서·부산엄궁·대구북부·강릉 등) 및 도매시장 코드 API 동기화 연동.
  - `apps/flutter_shell/test/market_prices_test.dart`: 대시보드 요약 카드 및 일별 시세 추이 차트 위젯 테스트 추가.
- 확인: 로컬 `dart analyze` 무결점 및 시세 위젯 테스트 7건 모두 통과.
- 빌드 및 Google Drive 업로드 (`cdfd67a`):
  - Android (`run 43815471899`, 성공): `Hangyeol-android-online-DEVELOPMENT-NOT-UPDATE-20261116-run43815471899-cdfd67a.apk` (152,078,360 bytes, SHA-256 `5f83fe0971a9961d05edf09255d472435cdd68511e056c6c54b603d0ee858952`) → https://drive.google.com/file/d/1Jjy8Y2pDI38xD1poy70V6IVKo3uajqHY/view
  - Windows (`run 43815476153`, 성공): `Hangyeol-windows-online-development-20261116-run43815476153-cdfd67a.zip` (13,808,569 bytes, SHA-256 `b4061ccbe2690daa5c450e0ccb33b3e4e18d50bf971fff2bda030b18aab4b181`) → https://drive.google.com/file/d/16018O_1Zc_hkSFAargNt40OOMc9vfSEu/view

## 2026-11-16 · Antigravity · 농산물 경매 시세 다품목 빠른 선택 및 품목 코드 API 전체 품목 선택 기능

- 요청: 자주 보는 품목(찰토마토, 일반토마토, 대추방울, 파프리카, 가지, 고추, 양배추, 브로콜리) 빠른 선택 칩과, 품목 코드 API(`Grid_20240626000000000668_1`) 연동 기반 전체 부류·품목·품종 검색/선택 시세 조회 지원.
- 변경:
  - `apps/flutter_shell/lib/src/market/market_prices.dart`:
    - 자주 보는 8개 품목 빠른 선택 ChoiceChip 제공.
    - `품목 코드로 전체 품목·품종 선택` 패널(`market-catalogue-panel`) 추가: 부류(`LARGE`) 필터, 품목·품종·코드 검색창(`market-item-search`), 품목 전체(`LARGE:MID`) 및 개별 품종(`LARGE:MID:SMALL`) 선택 조회, `품목 코드 API` 실시간 동기화 버튼(`market-sync-codes`) 제공.
  - `apps/flutter_shell/test/market_prices_test.dart`: 다품목 프리셋 및 품목 코드 카탈로그 검색·선택 위젯 테스트 추가.
- 확인: 로컬 `dart analyze` 무결점 및 시세 관련 위젯 테스트 7건 모두 통과.
- 빌드 및 Google Drive 업로드 (`6d7863a`):
  - Android (`run 43810821504`, 성공): `Hangyeol-android-online-DEVELOPMENT-NOT-UPDATE-20261116-run43810821504-6d7863a.apk` (152,070,652 bytes, SHA-256 `4972603f2473d8ed37c5fcf17e93e896c1c4b01e04fc3618bfd9c5e17eb8c9b0`) → https://drive.google.com/file/d/16za_AnW3rbvBxcR0PgGgY7_V_G3FQQJE/view
  - Windows (`run 43810824829`, 성공): `Hangyeol-windows-online-development-20261116-run43810824829-6d7863a.zip` (13,790,715 bytes, SHA-256 `acbd6e61b888ce830297d7748f9a127f2f52492ef7df90c4b66b6461656bc95d`) → https://drive.google.com/file/d/134OrO2vLWbsf5X3fSgq7DXwuAGeOAf3z/view

## 2026-11-16 · Antigravity · Android·Windows 개발 패키지 빌드 및 Google Drive 업로드

- 요청: `9d02119`(2자리 번호 고르기 로그인 및 하단 내비게이션 순서 반영본) 빌드 및 Drive 전달.
- 빌드(GitHub Actions `Client development packages`, `mode=online`):
  - Android (`run 43800072284`, 성공): `Hangyeol-android-online-DEVELOPMENT-NOT-UPDATE-20261116-run43800072284-9d02119.apk` (152,051,016 bytes, SHA-256 `d7bf460c5dd87e51cd8c4217bed90e0199eee212c4d6f353162cb22b053ab8cc`) — 개발용 debug 서명(기존 설치 앱 덮어쓰기 업데이트용 아님).
  - Windows (`run 43800075246`, 성공): `Hangyeol-windows-online-development-20261116-run43800075246-9d02119.zip` (13,776,778 bytes, SHA-256 `c3e1cc6e8575420182707622a3055a5c55f8057bc6a7031f6987ed7fcae85edc`).
- Drive 업로드 및 무결성(MD5·SHA-256) 검증 완료:
  - Android: https://drive.google.com/file/d/1ptuYG0wT6r0DMCB0bapZacfCqn8gQdYl/view
  - Windows: https://drive.google.com/file/d/1TDcjrNxgC3CQ42hhp23owrlMKUpg90TD/view
- 로컬 보관: `C:\Users\sango\Hangyeol-builds\20261116\`.

## 2026-11-16 · Antigravity · 기기 로그인 2자리 번호 고르기(Number Matching) 즉시 전환 (1번)

- 요청: 6자리 숫자 타이핑 없이 로그인 피싱을 막기 위해 2자리 번호 고르기 방식으로 즉시 전환.
- 변경:
  - `apps/flutter_shell/lib/src/serverless/client.dart`: `auth.start`의 `userCode`를 2자리 숫자(`^\d{2}$`)로 검증.
  - `apps/flutter_shell/lib/src/serverless/app.dart`: 로그인 대기 화면 중앙에 2자리 확인 번호 배지(`login-match-code`)를 크게 표시하고 브라우저의 3개 숫자 중 같은 번호를 누르도록 안내.
  - `apps/flutter_shell/test/serverless_auth_test.dart`, `auth_browser_test.dart`, `google_login_routing_test.dart`: 2자리 번호 기준 테스트 갱신.
- 확인: 로컬 `flutter analyze --no-pub` 및 인증 테스트 3개 파일 통과, `main` push 시 GitHub Actions `Client checks` 자동 실행.
- 주의: 서버(`OKHand/Hangyeol`의 `platform/apps-script-auth`)도 즉시 전환으로 함께 수정되었으며, 실제 Google Apps Script 반영과 앱 새 빌드 배포를 맞물려 진행해야 함.

## 2026-11-16 · Antigravity · `main` 브랜치 push 자동 검사 활성화 (3번-B)

- 요청: PR 없이 `main`에 직접 push할 때도 클라이언트 검사가 자동으로 돌도록 설정(옵션 B).
- 변경: `.github/workflows/client-checks.yml`, `README.md`, `CHANGELOG.md`.
- 확인: 로컬 `actionlint`로 워크플로 문법 검증. 문서 외 워크플로 파일 변경이 포함되어 push 시 GitHub Actions `Client checks` 실행됨(Public 저장소 무료 러너).
- 결정(사용자):
  - 3번은 B(`main` push 시 변경된 클라이언트만 자동 검사)로 확정.
  - 1번은 **번호 고르기(2자리 숫자 선택 탭)** 방식으로 진행 예정.

## 2026-11-16 · Antigravity · 전체 코드 리뷰 (코드 변경 없음)

- 요청: GitHub와 PC(`C:\Users\sango`)의 한결씨드 온라인 리뷰.
- 변경: 코드 없음. 이 `CHANGELOG.md`와 AGENTS.md의 기록 규칙만 추가.
- 확인: 소스 읽기 검토만 수행. 빌드·테스트·Actions 실행 없음.
- 결정(사용자):
  - 로그인 시 6자리 번호 입력은 계속 **사용하지 않음**. 대신 입력 없는 보완책을 검토한다.
  - Actions 사용량을 늘리지 않는 방식으로만 검사·브랜치 보호를 설정한다.
- 남은 일(클라이언트 관련):
  - 오프라인 상태로 앱 시작 시 로그인 화면으로만 떨어지는 문제 → "다시 연결" 제공.
  - `main` 직접 push 시 검사 미실행, 브랜치 보호 없음.
  - 정식 출시 전: 업데이트 허용 저장소(`OKHand/Hangyeol` 고정) 재결정, `APP_VERSION`/`APP_BUILD_NUMBER`
    주입, Windows ZIP 해시 확인.
  - 유지보수: `dart format`·린트 도입, `apps/web/src/App.tsx` 분리.
- 서버 측 상세 리뷰: Private `docs/code-review-online-2026-11-16.md`.

## 2026-11-16 이전

- `a0e1d7a` 하단 내비게이션 순서 변경: ERP / 작황 사진 / 농산물 시세 / 설정 ([RELEASE-STATUS.md](RELEASE-STATUS.md)).
- `097fe87` Private 저장소에서 클라이언트만 분리해 이 저장소 초기화.
