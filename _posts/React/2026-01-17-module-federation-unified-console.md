---
title: "Module Federation 기반 콘솔 통합기"
categories: [React]
tags: [React, Module Federation, MFE, Turborepo]
toc: true
toc_sticky: true
toc_label: "목차"
date: 2026-01-17
last_modified_at: 2026-12-01
header:
  teaser: /assets/images/posts/module-federation/overview-version-switch.gif
---
## 1. 개요

"차세대"라는 용어, 한 번쯤 들어보셨나요? 개발자에게는 꽤나 익숙한 단어입니다.

서비스를 오랫동안 운영하다 보면 기존 구조만으로는 감당하기 어려운 순간이 찾아오고, 이를 개선하기 위한 '차세대 버전'이 등장하기 마련이죠.

그리고 사내에서도 기존 인프라를 다루는 프로젝트(V1)와는 별개로, 새로운 인프라를 지원하는 차세대 프로젝트(V2)를 구축하는 일이 주어졌습니다.

신규 프로젝트를 진행하는 일 자체는 늘 하던 작업이라 익숙했지만, 다음과 같은 요구사항이 주어지면서, 이를 어떻게 구조에 녹여낼지 고민하게 되었습니다.

> "하나의 사이트에서 버튼 하나로 두 프로젝트를 자연스럽게 전환할 수 있고, 디자인과 UI 역시 기존 서비스의 스타일과 패턴을 일관되게 유지할 수 있도록 해주세요."

![버튼 하나로 V1과 V2 화면을 전환하는 모습]({{ site.image_base }}/module-federation/overview-version-switch.gif)

<br>

두 프로젝트는 모두 클라우드 자원을 다루는 서비스입니다. 내부 동작 방식에는 차이가 있지만, 서버나 스토리지 같은 자원을 생성하고 관리하고 삭제한다는 점에서 제공하는 기능은 상당히 유사하죠.

사용자 입장에서 V1과 V2는 서로 다른 두 사이트가 아니라 하나의 클라우드 서비스입니다. 특히 마이그레이션 기간에는 V1과 V2를 함께 사용하는 경우도 있기 때문에, 매번 별도의 사이트를 오가는 것보다 하나의 사이트 안에서 버튼 하나로 전환할 수 있는 편이 훨씬 직관적이고 편리합니다.

로그인은 한 번으로 충분해야 하고, 화면은 일관된 UI를 제공해야 하며, 프로젝트 간 전환도 같은 사이트 안에서 이동하는 것처럼 자연스러워야 했습니다.

하지만 개발 관점에서는 조금 더 복잡한 고민이 필요했습니다.

두 프로젝트는 배포 주기부터 API, 비즈니스 정책까지 서로 다른 독립적인 구조를 가지고 있었기 때문입니다. 사용자에게는 하나의 서비스처럼 보여야 하지만, 개발과 배포는 각 프로젝트의 독립성을 그대로 유지해야 했습니다.

그렇다면 이 두 가지 요구사항을 어떻게 동시에 만족시킬 수 있을까요?

이 글에서는 그 방법으로 Module Federation을 선택한 이유, 그리고 구조를 설계하며 마주한 문제와 해결 과정을 소개합니다.

## 2. 요구사항

통합 콘솔을 설계하며 정리한 요구사항은 다음과 같았습니다.

- 사용자는 하나의 버튼으로 V1·V2 화면을 자연스럽게 전환할 수 있어야 한다.
- 계정마다 접근할 수 있는 버전이 다르고, 신청 여부에 따라 이 범위가 바뀐다. 그래서 어떤 계정은 V1만, 어떤 계정은 V2만, 일부는 둘 다 쓸 수 있어야 한다.
- 로그인·세션은 한 번만 처리하고, V1·V2가 같은 인증 체계를 공유해야 한다.
- V1·V2는 서비스 정책과 API가 서로 다르므로, 한쪽의 변경이 다른 쪽에 영향을 주지 않아야 한다. (계정·사용자 정보처럼 일부 API는 공통으로 사용)
- 사용자에게 하나의 서비스로 보이도록 V1·V2의 화면 구성이 같아야 한다. (GNB·LNB, 카드, 서비스 신청 페이지 등)

## 3. 방안 탐색

그렇다면 앞서 정리한 요구사항을 어떻게 구현할 수 있을까요?

사실 구현에 정답이 있는 것은 아닙니다. 기존 프로젝트와 동일한 프로젝트를 하나 더 만들고, 공통 로직을 복사하는 방식으로도 충분히 요구사항을 충족할 수 있겠죠.

다만 단순히 요구사항을 충족하는 데 그치기보다는, 이후 기능이 추가되거나 변경되더라도 유연하게 대응할 수 있는 구조를 고민하고 싶었습니다.

고민 포인트는 크게 세 가지였습니다.

- **공통 UI 관리**: 중복되는 UI를 어떻게 관리하고 재사용할 것인가?
- **서비스 독립성**: 각 서비스의 독립성을 어떻게 유지할 것인가?
- **유지보수성**: 장기적으로 개발과 변경이 부담스럽지 않은 구조는 무엇인가? (미래의 우리 팀을 덜 고생시키려면?)

이러한 기준을 바탕으로 검토한 방식은 크게 두 가지였습니다.

<div class="notice">

  <p>1. 단일 앱: 하나의 프로젝트 안에서 라우터로 V1·V2 영역을 나누는 방식</p>
  <p>2. 앱 분리: V1·V2를 별도의 앱으로 나누는 방식</p>

</div>

### 3.1 단일 앱

React나 Next.js와 같은 프론트엔드 생태계에서 가장 먼저 떠올릴 수 있는 방식입니다. 하나의 프로젝트 안에서 라우트로 V1·V2 영역을 구분하고, 빌드와 배포도 하나로 관리합니다.

예를 들어 다음과 같은 구조로 구성할 수 있습니다.

```text
console/
├── package.json            # 의존성, 빌드 설정
├── src/
│   ├── routes/
│   │   ├── RootLayout.tsx  # 공통 레이아웃(GNB·LNB), 인증 가드
│   │   ├── v1/             # V1 페이지 (/v1/*)
│   │   └── v2/             # V2 페이지 (/v2/*)
│   ├── features/
│   │   ├── v1/             # V1 전용 API·정책 로직
│   │   └── v2/             # V2 전용 API·정책 로직
│   └── shared/             # 공통 UI, 테마, 인증
└── dist/                   # 통합 빌드 결과물
```

두 서비스의 서로 다른 로직과 코드는 폴더 구조와 컨벤션을 통해 관심사를 분리해 관리할 수 있습니다. 공통 UI와 인증 로직은 별도 폴더에 두고, 각 서비스의 페이지와 비즈니스 로직은 독립된 영역에 배치합니다.

여기에 라우트 단위 code splitting을 적용하면 필요한 페이지의 번들만 불러올 수 있어 리소스 로드 측면의 불필요한 부하도 줄일 수 있습니다.

React Router에서는 다음과 같이 라우트별 지연 로딩을 적용할 수 있습니다.

```tsx
const router = createBrowserRouter([
  {
    path: "/",
    element: <RootLayout />, // 공통 레이아웃 처리
    children: [
      {
        path: "v1/*",
        lazy: () => import("./routes/v1"),
      },
      {
        path: "v2/*",
        lazy: () => import("./routes/v2"),
      },
    ],
  },
]);
```

RootLayout에서 공통 레이아웃과 인증을 처리하고, V1·V2 페이지는 해당 라우트에 접근할 때 각각 불러오는 구조라고 할 수 있겠네요.

이 방식의 가장 큰 장점은 별도의 인증 공유 로직을 구현할 필요 없이, 하나의 프로젝트 안에서 인증과 상태를 자연스럽게 공유할 수 있다는 점입니다.

굳이 복잡한 구조를 도입하기보다는 하나의 프로젝트에서 통합함으로써 간결하게 요구사항을 충족시킬 수 있지 않을까요?

그러나 문제는 빌드와 배포가 하나라는 점이었습니다.

두 서비스는 API·정책 및 릴리즈 주기가 엄연히 다르다는 사실에도 불구하고 두 서비스가 하나의 배포에 묶이게 됩니다.

### 3.2 앱 분리

그렇다면 V1과 V2를 별도의 앱으로 나누는 방안은 어떨까요? 두 앱을 나누면 단일 앱에서는 얻기 어려운 이점이 두 가지 있었습니다.

**첫 번째는 각 애플리케이션의 빌드와 배포를 독립적으로 관리할 수 있다는 점입니다.**
{: .gap}

V1의 기능을 수정하더라도 V2를 다시 빌드하거나 배포할 필요가 없습니다.

각 서비스가 서로 다른 개발 및 릴리즈 주기를 가져가더라도 독립적으로 대응할 수 있습니다.

V1은 기존 레거시 서비스로 유지보수 위주의 변경이 이루어지는 반면, 신규 기능 개발과 주요 업데이트는 주로 V2에서 이루어진다는 환경적 특성 탓에, 두 프로젝트의 개발 빈도와 방향이 다른 만큼, 빌드와 배포 체계를 분리했을 때 얻을 수 있는 이점은 중요하게 고려되어야 한다고 생각했습니다.

**두 번째는 관심사와 책임을 프로젝트 단위로 명확하게 분리할 수 있다는 점입니다.**
{: .gap}

V1과 V2는 같은 클라우드 서비스를 다루지만, 서로 다른 서비스 정책과 API 엔드포인트를 사용하는 별개의 프로젝트입니다. 실제로 각 프로젝트에서 전역적으로 관리하는 로직에도 차이가 있었습니다.

예를 들어 인터셉터를 통한 공통 API 처리 방식이나 React Query의 전역 에러 처리 및 재시도 정책 등 애플리케이션 전반에 영향을 미치는 로직이 프로젝트별로 다르게 구성되어 있었습니다.

저희는 이러한 차이를 하나의 프로젝트 안에서 규칙으로 구분하기보다, 애초에 별도의 프로젝트로 분리해 각자의 의존성과 설정, 비즈니스 로직을 독립적으로 관리하고 싶었습니다.

단순히 코드를 나누는 것을 넘어, 서비스 간 경계를 코드 구조 자체로 명확하게 만들고 싶었기 때문입니다.

그럼 이어서, 실제 앱 분리 방식을 보다 구체적으로 고민해볼까요?
{: .gap}

나눈 두 앱을 하나의 서비스처럼 보이게 하는 가장 단순한 방법은 URL로 구분하는 것입니다. V1은 `/v1`, V2는 `/v2`에 각각 배포하고, 전환 버튼은 링크로 이동시키면 됩니다.

두 앱을 각자 배포하면 되니 독립 배포는 오히려 더 단순해지고, 같은 도메인 아래 있으니 로그인 쿠키도 그대로 공유됩니다. 두 콘솔의 화면을 같게 맞추는 일도 공통 패키지로 해결할 수 있습니다.

그러나 이 방법에도 두 가지 문제가 있습니다.

첫째, 전환할 때마다 앱이 처음부터 다시 시작됩니다. `/v1`에서 `/v2`로 가는 일이 다른 사이트로 이동하는 것과 같아지기 때문입니다. 이미 받은 파일은 브라우저 캐시에서 꺼낼 수 있지만, 앱을 다시 실행하고 화면을 그리는 과정을 처음부터 다시 거칩니다.

둘째, 로그인과 진입을 맡을 곳이 애매해집니다. 쿠키는 공유되더라도, 로그인 흐름이나 세션 관리처럼 두 앱에 공통으로 필요한 처리는 누군가 맡아야 합니다. 이 로직을 두 앱에 똑같이 만들어야 할까요?

그래서 추가로 검토한 방식이 **마이크로 프론트엔드(Micro Frontends)** 입니다.
{: .gap}

마이크로 프론트엔드는 하나의 프론트엔드 애플리케이션을 여러 개의 독립적인 앱으로 나누어 개발하고, 이를 사용자에게는 하나의 서비스처럼 제공하는 아키텍처입니다.

이번 프로젝트를 예시로 표현하자면 V1과 V2를 각각 별도의 프로젝트로 구성하고, 두 앱을 감싸 조합하는 Shell 앱에서 런타임에 하나의 서비스로 제공하는 형태입니다.

```text
console/
├── shell/            # 앱 통합 및 인증
│   ├── package.json
│   ├── src/
│   └── dist/
│
├── v1/               # V1 애플리케이션
│   ├── package.json
│   ├── src/
│   └── dist/
│
├── v2/               # V2 애플리케이션
│   ├── package.json
│   ├── src/
│   └── dist/
│
└── core/             # 공통 UI, 테마 등
    ├── package.json
    └── src/
```

![Shell이 V1·V2 앱을 감싸 화면 영역에 끼워 넣는 구조]({{ site.image_base }}/module-federation/shell-compose.gif)

Shell이 로그인과 진입을 한 곳에서 맡고, 두 앱은 Shell 안에서 필요한 앱만 바꿔 끼우기 때문에 전환할 때 페이지 전체가 다시 시작되지 않고, 앞에서 본 앱 분리의 이점도 그대로 유지될 수 있습니다.

이러한 이유로 Shell이 두 앱을 조합하는 마이크로 프론트엔드 구조를 선택했습니다.

### 3.3 Module Federation

마이크로 프론트엔드의 구현 방식에는 여러 가지가 있습니다.


|                  | iframe        | 스크립트 직접 로딩                      | Module Federation      |
| ---------------- | ------------- | ------------------------------- | ---------------------- |
| 렌더링 위치           | 별도 문서         | 같은 문서, 별도 React 트리              | 같은 문서, Shell의 React 트리 |
| 버전 전환            | 앱 전체 재시작      | 앱 단위 마운트·언마운트                   | 컴포넌트 교체(SPA 이동)        |
| 독립 배포 시 진입 파일 탐색 | URL만 알면 됨     | manifest 로더 직접 구현               | 고정된 `remoteEntry.js`   |
| 공통 라이브러리         | 앱마다 각자 로드     | 앱마다 각자 로드(직접 맞추려면 import map 등) | `shared` 설정으로 지정       |
| 앱 간 통신           | `postMessage` | `window`·`CustomEvent`          | 모듈 import(타입 선언 가능)    |
| 기존 앱 이식 비용       | 가장 낮음         | 중간                              | 중간                     |


구현 방법은 다양하지만, 앞서 정리한 요구사항을 기준으로 비교했을 때 Module Federation이 가장 적합했습니다. 같은 문서 안에서 하나의 앱처럼 화면을 전환할 수 있고, Remote의 진입 파일 탐색이나 공통 라이브러리 공유 기능도 별도로 구현할 필요가 없었기 때문입니다.

구현 도구로는 기존 V1이 이미 Vite 기반이었기 때문에, webpack으로 옮기지 않고 Vite 플러그인을 선택했습니다.

## 4. 구조 설계

전체 스택은 React 18과 Vite를 기반으로 합니다. pnpm workspace와 Turborepo로 구성한 모노레포 안에 Shell·V1·V2 세 앱과 공통 패키지를 두고, `@originjs/vite-plugin-federation` 플러그인으로 세 앱을 런타임에 조합했습니다.

> **참고: `@originjs/vite-plugin-federation`**
>
> 작업 당시(Vite 5·7)에는 이 플러그인으로 충분히 동작했지만, 현재는 Vite 8과 호환되지 않는다는 이슈가 올라와 있고([#740](https://github.com/originjs/vite-plugin-federation/issues/740)), 유지보수도 활발하지 않은 상태입니다([#748](https://github.com/originjs/vite-plugin-federation/issues/748)). 지금 새로 시작한다면 Module Federation 팀이 직접 관리하는 [`@module-federation/vite`](https://github.com/module-federation/vite)를 고려하는 게 좋을 것 같습니다.

### 4.1 전체 구조와 역할 분담

전체 프로젝트의 구조는 다음과 같습니다.

```text
console/
├── shell/                        # Host
│   └── routes/
│       ├── login/                # 로그인
│       └── _after-login-layout/  # 인증 및 접근 제어
│           ├── route.tsx
│           ├── v1/
│           │   └── $/            # V1 Remote 로드
│           └── v2/
│               └── $/            # V2 Remote 로드
│
├── v1/                           # Remote
│   └── src/
│       └── App.tsx               # V1 애플리케이션 진입점
│
├── v2/                           # Remote
│   └── src/
│       └── App.tsx               # V2 애플리케이션 진입점
│
└── packages/
    └── core/                     # @console/core
        └── ...                   # 공통 UI 및 로직
```

전체 구조는 크게 세 가지 역할로 나눌 수 있습니다.

- **Shell (Host)**: 서비스 진입점으로 로그인, 인증 및 접근 제어를 담당하고, 사용자가 선택한 버전의 Remote를 로드합니다.
- **V1 (Remote)**: 기존 클라우드 콘솔의 화면과 기능을 담당합니다.
- **V2 (Remote)**: 차세대 클라우드 콘솔의 화면과 기능을 담당합니다.
- **@console/core**: V1과 V2에서 공통으로 사용하는 UI 컴포넌트와 로직을 제공합니다.

이처럼 Shell은 서비스의 진입과 공통 환경을, V1·V2는 각자의 서비스 화면을, @console/core는 앱 간 공통 요소를 담당하도록 역할을 구분했습니다.

Shell에서 로그인, 인증 및 접근 권한을 확인한 후 Remote를 렌더링하므로, V1·V2는 인증을 신경 쓰지 않고 각자의 비즈니스 로직에 집중할 수 있습니다.

계정마다 접근할 수 있는 버전을 확인하는 로직은 core에 두었습니다. Shell은 이 로직으로 로그인 후 첫 화면을 정하고, 각 Remote도 초기 진입 시 같은 로직으로 한 번 더 확인해 주소를 직접 입력해 들어온 경우를 처리했습니다.

### 4.2 런타임 조합 설정

Module Federation은 각자 독립적으로 빌드된 애플리케이션의 모듈을 런타임에 불러와 조합할 수 있습니다.

이때 앱을 불러오는 쪽을 Host, 모듈을 제공하는 쪽을 Remote라고 합니다. Remote는 빌드 과정에서 `remoteEntry.js`라는 진입점 파일을 생성하고, Host는 해당 파일의 주소를 통해 필요한 모듈을 불러옵니다.

이 프로젝트에서는 Shell이 Host, V1과 V2가 각각 Remote입니다.

각 앱의 역할에 따른 설정은 다음과 같습니다.

#### Shell: Remote를 불러오는 쪽

Shell에서는 V1과 V2를 Remote로 등록하고, 각 Remote의 진입점 주소를 환경 변수로 관리합니다.

```ts
// shell/vite.config.ts
federation({
  name: "shell",
  remotes: {
    v1: env.VITE_V1_REMOTE_URL,
    v2: env.VITE_V2_REMOTE_URL,
  },
  shared: ["react", "...모듈"],
});
```

이렇게 등록한 Remote는 일반적인 동적 import와 유사한 방식으로 불러올 수 있습니다.

```tsx
// shell/src/routes/_after-login-layout/v1/$.tsx
export const Route = createFileRoute("/_after-login-layout/v1/$")({
  component: () => (
    <Suspense fallback={<Loading />}>
      <V1App />
    </Suspense>
  ),
});

const V1App = lazy(() => import("v1/App"));
```

`/v1/*` 경로에 진입하면 Shell은 `v1/App`을 불러와 화면에 렌더링합니다. 해당 경로는 로그인 여부를 확인하는 `_after-login-layout` 하위에 있으므로, 인증이 완료된 이후에 Remote가 로드됩니다.

#### Remote: 화면을 내보내는 쪽

V1과 V2에서는 Shell에 제공할 모듈을 `exposes`에 등록합니다.

```ts
// v1/vite.config.ts
federation({
  name: "v1",
  filename: "remoteEntry.js",
  exposes: {
    "./App": "./src/App.tsx",
  },
  shared: [
    "react",
    "react-dom",
    "@tanstack/react-query",
    "@tanstack/react-router",
    "zustand",
    // ...그 외 싱글 인스턴스로 유지해야 하는 모듈
  ],
});
```

`exposes`에는 Shell에 공개할 모듈을, `shared`에는 React처럼 싱글 인스턴스로 유지해야 하는 모듈을 지정합니다.

이렇게 하면 Shell은 Remote 내부의 페이지나 라우팅 구조를 알 필요 없이, 애플리케이션 단위로 불러와 렌더링할 수 있습니다. 따라서 각 Remote의 내부 구조가 변경되더라도 Shell에 미치는 영향을 줄일 수 있습니다.

라우팅도 같은 방식으로 역할을 분리했습니다. Shell 라우터는 `/v1/*`와 같이 경로의 앞부분을 기준으로 실행할 Remote를 결정하고, 나머지 경로는 해당 Remote의 라우터가 처리합니다. 이때 Shell과 Remote는 동일한 URL을 공유하며, Remote는 현재 경로를 기준으로 내부 페이지를 렌더링합니다.

![Shell 라우터가 경로에 맞는 Remote를 불러와 화면에 렌더링하는 과정]({{ site.image_base }}/module-federation/shell-remote-routing.gif)

### 4.3 역방향 참조

프로젝트를 전환하는 과정은 어떻게 처리해야 할까요?

앞서 설명했듯 Shell은 프로젝트의 진입과 렌더링을 담당하고, 각 Remote는 자신의 비즈니스 로직과 내부 라우팅을 담당하도록 역할을 분리했습니다. 이 구조에서는 버전 전환을 담당하는 라우터도 Shell에 있기 때문에, V1이나 V2에서 다른 버전으로 이동하려면 Remote에서 Shell의 라우터를 제어할 방법이 필요했습니다.

다행히 프로젝트별 경로가 URL에 구분되어 있으므로 `location.href`를 이용해 주소를 직접 변경하는 방법을 사용할 수 있겠네요. 그러나 이 방식은 브라우저가 페이지 전체를 다시 불러오기 때문에 Shell과 Remote가 다시 초기화됩니다. 결국 URL로 앱을 분리했을 때와 마찬가지로 페이지를 새로 로드하게 되어, Module Federation을 통해 런타임에 앱을 조합하는 이점을 충분히 살리기 어렵습니다.

그렇다면 페이지 전체를 다시 로드하지 않으면서 Remote에서 Shell의 라우팅 기능을 사용할 수는 없을까요?

#### Remote에서 Shell의 기능을 참조하기

Module Federation의 `exposes`와 `remotes` 설정을 활용하면 반대 방향의 참조도 구성할 수 있습니다. 기존에는 Shell이 V1과 V2를 Remote로 등록해 모듈을 가져왔다면, 이번에는 반대로 Shell이 필요한 기능을 외부에 노출하고 V1과 V2에서 이를 가져오도록 했습니다.

이를 위해 Zustand로 Shell의 라우터를 제어하는 함수를 store에 정의하고, 해당 모듈을 외부에 노출했습니다.

```ts
// shell/vite.config.ts (요약)
federation({
  name: "shell",
  filename: "remoteEntry.js",
  exposes: {
    "./shellStore": "./src/shared/stores/shell.ts",
  },
  // ...
});

// v1/vite.config.ts (요약)
federation({
  name: "v1",
  remotes: {
    shell: env.VITE_SHELL_REMOTE_URL,
  },
  // ...
});
```

Shell이 외부에 노출하는 것은 Shell의 라우터를 제어하는 함수가 담긴 store입니다.

```ts
// shell/src/shared/stores/shell.ts — "./shellStore"로 노출
export const useShellStore = create<ShellState>(() => ({
  navigateShell: (options) => router.navigate(options), // Shell의 라우터
}));
```

Remote에서는 이 store를 import한 뒤, `ShellProvider`에 필요한 함수를 전달합니다. Provider 자체는 Remote가 직접 구성하고, Provider에 전달할 값만 Shell에서 가져오는 구조입니다.

함수는 Context로 내려 주어, 여러 컴포넌트에서 사용하더라도 매번 Props로 전달하지 않아도 되도록 했습니다.

```tsx
// v1/src/App.tsx (요약)
import { useShellStore } from "shell/shellStore"; // Shell이 노출한 모듈

const App = () => {
  const { navigateShell } = useShellStore();

  return (
    <ShellProvider value={navigateShell}>
      <RouterProvider router={router} /> {/* V1 자신의 라우터 */}
    </ShellProvider>
  );
};
```

이제 core의 버전 선택기에서는 Context를 통해 함수를 가져와 호출하기만 하면 됩니다.

```tsx
// @console/core — 버전 선택기 (요약)
const { navigateShell } = useShell();

<Button variant="link" onClick={() => navigateShell({ to: "/v2" })}>
  V2
</Button>;
```

즉 core의 컴포넌트는 `shell/shellStore`를 직접 import하지 않고 `useShell`이라는 인터페이스만 사용합니다. 이 함수가 어디서 어떻게 오는지는 Remote의 `App.tsx`에 감춰져 있으므로, Shell 쪽 구현이 바뀌더라도 사용처는 그대로 두고 `App.tsx`에서 넘겨주는 값만 바꾸면 됩니다.

다만 이 구조에서는 Shell과 Remote가 서로를 참조하는 양방향 의존이 생긴다는 점은 고려해야 합니다.

### 4.4 공통 패키지 관리

공통 코드는 워크스페이스로 관리했습니다.

워크스페이스는 하나의 저장소에서 여러 프로젝트와 패키지를 함께 관리하는 구조입니다. 이를 활용해 공통 코드를 `@console/core`라는 별도 패키지로 분리하고, Shell과 V1, V2에서 함께 참조하도록 구성했습니다.

```jsonc
// v1/package.json (v2, shell도 동일)
{
  "dependencies": {
    "@console/core": "workspace:*",
  },
}
```

`workspace:*`는 pnpm workspace를 통해 같은 저장소 내의 패키지를 참조하는 방식입니다. 별도로 npm 레지스트리에 배포하지 않아도 각 앱에서 공통 코드를 사용할 수 있습니다.

또한 core는 별도의 빌드 결과물 대신 TypeScript 소스를 직접 참조하도록 구성했습니다. pnpm workspace가 각 앱의 `node_modules`에 core를 연결하고, `package.json`의 `exports`에서 빌드된 파일이 아닌 소스 파일을 가리키도록 설정했습니다.

```jsonc
// packages/core/package.json
{
  "name": "@console/core",
  "exports": {
    "./shared/ui": "./src/shared/ui/index.tsx",
    "./shared/hooks": "./src/shared/hooks/index.ts",
    "./entities/*": "./src/entities/*/index.ts",
    "./widgets/*": "./src/widgets/*/index.ts",
    // ...
  },
}
```

core와 각 앱의 코드를 함께 수정하는 경우가 많았기 때문에, 별도의 빌드 과정을 거쳐야 하는 번거로움을 줄이고자 소스를 직접 참조하는 방식을 선택했습니다. 이를 통해 core의 수정 사항을 각 앱의 개발 환경에 바로 반영할 수 있고, 별도의 타입 선언 파일 없이 소스에서 타입을 확인할 수 있습니다.

```tsx
// V1 레이아웃 (구성 예시)
import { 공통헤더, 버전선택기, 공통사용자메뉴 } from "@console/core";
import { V1전용메뉴 } from "./V1전용메뉴";

export const V1Layout = () => (
  <>
    <공통헤더>
      <버전선택기 />      {/* core */}
      <V1전용메뉴 />      {/* V1 전용 */}
      <공통사용자메뉴 />  {/* core */}
    </공통헤더>
    <Outlet />            {/* V1 페이지 */}
  </>
);
```

![core의 공통 부품과 각 앱의 전용 부품이 모여 화면을 구성하는 모습]({{ site.image_base }}/module-federation/core-app-composition.gif)

이처럼 공통으로 유지해야 하는 UI와 로직은 core에서 관리하고, 각 앱의 요구사항에 따라 달라지는 구성은 개별 프로젝트에서 담당하도록 경계를 나눴습니다.

API와 전역 설정에도 같은 기준을 적용했습니다. 공통으로 사용하는 데이터와 로직은 core에서 제공하되, Axios 인스턴스나 인터셉터처럼 앱마다 정책이 달라질 수 있는 부분은 각 앱에서 관리했습니다.

이러한 구조를 통해 공통 코드의 중복을 줄이는 동시에, 앱별 정책과 책임을 분리해 각 프로젝트의 독립성을 유지할 수 있었습니다.

### 4.5 배포 구조

Shell·V1·V2는 각각 별도의 주소에 배포되는 웹 앱입니다. Shell은 환경 변수에 설정된 주소를 통해 Remote의 `remoteEntry.js`를 불러오므로, Remote를 새로 배포하면 Shell을 다시 배포하지 않아도 이후 접속부터 변경된 버전을 사용할 수 있습니다.

CI 파이프라인에도 앱마다 배포 작업을 따로 구성해, 변경된 앱만 선택적으로 배포할 수 있도록 했습니다.

## 5. 구조가 만든 비용

"은탄환은 없다"라고 하던가요? 이러한 구조로 앱을 설계하며 얻은 이점도 있었지만, 그만큼 신경 써야 할 부분도 생겼습니다.

### 5.1 CORS

CORS(Cross-Origin Resource Sharing)는 서로 다른 출처(Origin) 간의 리소스 요청을 제어하는 브라우저의 보안 정책입니다. Shell과 Remote는 서로 다른 서브도메인에 배포되어 서로 다른 출처를 가집니다. 따라서 Shell에서 Remote의 `remoteEntry.js`를 불러올 때 브라우저의 CORS 정책에 따라 요청이 차단될 수 있습니다.

이를 해결하기 위해 Nginx에서 허용된 서브도메인 패턴에 해당하는 요청에만 `Access-Control-Allow-Origin` 헤더를 동적으로 응답하도록 설정했습니다.

### 5.2 Remote 주소로 직접 접근하는 경우

V1과 V2도 각각 독립적인 주소를 가진 웹 앱이므로, 사용자가 Remote의 주소로 직접 접근할 수 있습니다. 이 경우 Shell을 거치지 않기 때문에 Shell에서 수행하는 로그인 및 접근 권한 확인도 수행되지 않습니다.

그러나 이는 의도된 동작이 아니죠.

각 Remote의 애플리케이션 로직은 Shell에서 인증과 접근 권한 확인을 마쳤다는 전제하에 동작합니다. 따라서 Remote에 직접 접근하더라도 Shell의 인증 절차를 거치도록 처리할 필요가 있었습니다.

이를 위해 운영 빌드에서만 Remote의 `index.html`에 포함된 앱 진입 스크립트를 Shell로 리다이렉트하는 스크립트로 교체하는 Vite 플러그인을 만들어 두 Remote에 적용했습니다.

Shell이 Remote를 불러올 때는 `index.html`이 아닌 `remoteEntry.js`를 통해 모듈을 가져옵니다. 따라서 `index.html`의 진입 스크립트를 변경해도 Shell을 통한 통합 실행에는 영향을 주지 않습니다.

```ts
// @console/core/shared/plugins/html-redirect-plugin.ts (요약)
const ENTRY_SCRIPT = '<script type="module" src="/src/main.tsx"></script>';

transformIndexHtml(html) {
  if (config.command === "serve" || config.mode === "preview") return html; // 개발·프리뷰는 제외

  if (!shellUrl) throw new Error("[html-redirect] VITE_SHELL_BASE_URL이 설정되지 않았습니다.");
  if (!html.includes(ENTRY_SCRIPT)) throw new Error("[html-redirect] 진입 스크립트를 찾지 못했습니다.");

  return html.replace(ENTRY_SCRIPT, `<script>window.location.replace('${shellUrl}');</script>`);
}
```

다만 개발 서버와 프리뷰 환경에서는 Remote를 단독으로 실행해 개발하거나 빌드 결과물을 확인할 수 있어야 했기 때문에 리다이렉트를 적용하지 않도록 예외 처리했습니다.

### 5.3 core의 대가

개발 환경에서는 문제가 없었지만, 배포 환경에서 core 컴포넌트의 일부 스타일이 누락되는 문제가 발생했습니다.

원인은 무엇이었을까요?

설명에 앞서 저희 팀에서는 Tailwind 기반의 디자인 시스템을 사용하고 있습니다.

Tailwind는 설정된 `content` 경로에 포함된 파일을 분석해 실제 사용되는 클래스만 CSS로 생성합니다. 즉, 분석 대상에 포함되지 않은 파일에서 사용하는 클래스는 사용되지 않는 것으로 판단해 최종 CSS 생성 과정에서 제거됩니다.

문제는 core가 별도의 패키지로 분리되어 있었지만, 각 앱의 Tailwind 설정에는 core 소스 경로가 포함되어 있지 않았다는 점입니다. 이 때문에 개발 환경에서는 문제가 드러나지 않았지만, 배포 빌드에서는 core 컴포넌트에서 사용하는 일부 클래스가 CSS 생성 대상에서 누락되었습니다.

이를 해결하기 위해 각 앱의 Tailwind 설정에 core 소스 경로를 추가했습니다.

```ts
// v1/tailwind.config.ts
content: [
  "./src/**/*.{ts,tsx}",
  "../packages/core/src/**/*.{ts,tsx}", // core 소스도 분석 대상에 포함
],
```

이처럼 코드를 별도의 모듈로 분리하면 코드 자체뿐 아니라, 해당 코드를 분석하고 변환하는 빌드 도구의 설정에서도 누락되는 부분이 없는지 살펴봐야 합니다.
코드의 경계를 나누는 것만으로 관심사가 완전히 분리되는 것은 아니며, 빌드와 실행 과정에서 각 모듈이 어떻게 처리되는지도 함께 고려해야 했습니다.

- [Tailwind v3 – Content Configuration](https://v3.tailwindcss.com/docs/content-configuration)
- [Tailwind v4 – Detecting classes in source files](https://tailwindcss.com/docs/detecting-classes-in-source-files)

### 5.4 공유 라이브러리

두 개의 앱을 하나로 조합하는 구조는 라이브러리의 공유 방식도 함께 관리해야 한다는 것을 의미합니다.

특히 React, TanStack Router, Zustand처럼 앱 간에 동일한 인스턴스를 공유해야 하는 라이브러리를 각 앱에서 별도로 사용하면 서로 다른 인스턴스로 동작하면서 React의 Hook 호출 오류가 발생하거나 Zustand store가 앱마다 별도로 생성되는 문제가 생길 수 있습니다.

문제는 이러한 공유 설정이 라이브러리 자체에만 국한되지 않는다는 점입니다. React에 의존하는 라이브러리도 내부적으로 별도의 React 인스턴스를 참조하지 않도록 주의해야 했습니다.

실제로 배포 후 일부 화면이 정상적으로 렌더링되지 않는 문제가 있었습니다. 원인을 확인해 보니 `react-to-print`가 CommonJS 방식으로 React를 참조하면서 Shell의 공유 모듈이 아닌 Remote 번들에 포함된 별도의 React 인스턴스를 사용하고 있었습니다. 해당 모듈도 Shell의 React를 공유하도록 설정한 뒤에야 문제가 해결되었습니다.

이처럼 새로운 라이브러리를 추가할 때마다 Shell·V1·V2 세 앱의 공유 설정([4.2 Remote 설정](#remote-화면을-내보내는-쪽) 참고)을 함께 확인해야 한다는 관리 부담도 있었습니다.

## 6. 정리

처음 질문으로 돌아가 보겠습니다. 사용자에게는 하나의 서비스처럼 보이면서, 개발과 배포는 각 프로젝트의 독립성을 유지하려면 어떻게 해야 할까요?

저희는 Shell이 로그인과 접근 제어를 맡고, 각자 배포된 V1·V2를 Module Federation으로 런타임에 불러오는 구조로 이 문제를 풀었습니다. 세 가지 기준에 비춰 보면 다음과 같습니다.

- **공통 UI 관리**: GNB·LNB 같은 공통 화면과 로직은 @console/core 한 곳에서 관리하고, 세 앱이 함께 사용합니다.

- **서비스 독립성**: V1을 수정해도 V2를 다시 빌드하거나 배포하지 않습니다. Remote를 새로 배포해도 Shell은 그대로 둔 채 변경된 버전이 반영됩니다.

- **유지보수성**: 인증과 접근 제어는 Shell, 각 버전의 화면은 Remote, 공통 요소는 core가 맡습니다. 역할이 나뉘어 있어 변경이 생겼을 때 고쳐야 하는 범위를 빠르게 파악할 수 있습니다.

직접 운영해 보며 가장 체감이 컸던 장점은 전역 동작을 Shell 한 곳에서 관리할 수 있다는 점이었습니다.

예를 들어 일정 시간 사용자 활동이 없으면 로그아웃하는 기능은 Shell에서 한 번만 구현하면 됐습니다. Remote가 같은 문서 안에서 동작하기 때문에 V1이나 V2 화면에서 발생한 클릭과 키보드 입력도 별도의 이벤트 전달 없이 Shell에서 감지할 수 있었기 때문입니다. iframe을 사용했다면 이러한 활동을 `postMessage`로 전달하거나 별도의 예외 처리를 구현해야 했겠죠.

반면 앱을 나누면서 새로운 고민거리도 생겼습니다. 하나의 앱일 때는 고려하지 않아도 됐던 문제들을 마주했고, 이를 해결하기 위한 추가적인 설정과 예외 처리도 필요했습니다. 기존과는 다른 형태의 복잡도가 생겼고, 그만큼 트러블슈팅을 겪기도 했습니다.

그런 과정이 있었지만, 프로젝트의 특성과 요구사항을 살펴보고 여러 선택지의 장단점을 비교하며 저희에게 가장 적합한 구조를 고민하는 과정 자체가 너무 즐거웠습니다.

지금의 구조보다 더 나은 방법이 있을 수도 있겠죠. 하지만 정답이 정해져 있지 않은 문제를 고민하고, 직접 적용하며, 그 과정에서 마주한 문제를 해결해 본 경험은 앞으로 또 다른 기술적 선택과 문제 해결에 좋은 밑거름이 될 것이라 생각합니다.

## 참고자료

- [Module Federation (공식 문서)](https://module-federation.io/)
- [Webpack — Module Federation](https://webpack.js.org/concepts/module-federation/)
- [@originjs/vite-plugin-federation](https://github.com/originjs/vite-plugin-federation)
- [@module-federation/vite](https://github.com/module-federation/vite)