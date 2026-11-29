# Claude API 키 발급받기

말뭉치의 **하루 정리**는 받아쓴 글을 Claude로 정리합니다. 이 기능을 쓰려면 본인의 Claude API 키가 필요해요. 5분 정도 걸려요.

> 화면은 2026년 11월 기준이에요. Claude Console의 화면이나 문구가 바뀌었을 수 있어요.

## 먼저 알아둘 것

- **키는 본인 것이에요.** 말뭉치는 키를 이 기기의 키체인에만 저장하고, 개발자에게 보내지 않아요.
- **크레딧을 충전해야 해요.** 키를 만들어도 크레딧이 없으면 동작하지 않아요. 쓴 만큼 요금이 나가요.
- **Claude 앱 구독(Pro·Max)과는 별개예요.** 구독이 있어도 API 사용 요금은 따로 내요.
- 정확한 요금과 최소 충전 금액은 Console의 결제 화면에서 확인해 주세요.
- 하루 정리에는 **받아쓴 글만** 보내요. 오디오, 파일 이름, 녹음 제목은 보내지 않아요.

## 1. 앱에서 안내 열기

말뭉치 **설정**의 "하루 정리 (Claude)"에서 **API 키는 어디서 받나요?**를 누르면 같은 순서의 안내가 나와요. 아래의 **키 발급 페이지 열기**를 누르면 Console이 열려요.

![앱 설정의 API 키 안내](images/01-app-guide.png)

## 2. Console에 로그인하기

Claude Console(`platform.claude.com`)이 열리면 Google 계정이나 이메일로 로그인해요. 쿠키 안내가 나오면 원하는 대로 고르시면 돼요.

![Claude Console 로그인](images/02-console-login.png)

로그인하면 **API keys** 화면으로 가요. 이 화면에서 **Create key**를 눌러요.

![API keys 화면](images/03-api-keys-empty.png)

"With identity federation, you don't need an API key" 안내 창이 먼저 뜨면 **Continue with an API key**를 눌러요. 그 창은 클라우드나 CI 환경을 위한 안내이고, 휴대폰 앱에서 쓰는 키와는 관계가 없어요.

![identity federation 안내 창](images/04-identity-federation.png)

## 3. 키 만들기

**Create API key** 창에서 정해요.

![Create API key 창](images/05-create-key-form.png)

| 항목 | 설명 |
|---|---|
| **Name** | 알아볼 이름. 예: `malmungchi-iphone` |
| **Expires** | 기본은 30일이에요. 30일이 지나면 하루 정리가 키 오류로 실패해요. 더 긴 기간이나 **Never**도 고를 수 있지만, 오래 쓰는 키는 유출됐을 때 위험이 커요. 키를 안전하게 보관할 수 있을 때만 쓰세요. |
| **Linked account**, **Scope** | 기본값(본인 계정, Default workspace) 그대로 두면 돼요. |

**Expires**를 **Never**로 바꾸면 아래 경고가 나와요. 유출 위험이 커지니 읽어 보고 정하세요.

![Never를 고르면 나오는 경고](images/06-expires-never-warning.png)

정했으면 **Create key**를 눌러요.

## 4. 키 복사하기

**Save your API key** 창에 키가 한 번만 보여요. **Copy key**를 눌러 바로 복사해요.

![키 복사 창. 키는 가렸어요](images/07-save-key-blurred.png)

- 창을 닫으면 **키를 다시 볼 수 없어요.** 잃어버리면 새로 만들어야 해요.
- 이 창은 **스크린샷으로 찍지 마세요.** 키가 그대로 찍혀요.
- "This key won't work until you add credits."라고 나오면 **Add credits**에서 크레딧을 충전해야 해요.

**Done**을 누르면 키 목록에 방금 만든 키가 나와요.

![키가 만들어졌어요](images/08-key-created.png)

## 5. 말뭉치에 붙여넣기

1. 말뭉치 **설정**의 "하루 정리 (Claude)"로 가요.
2. 입력칸 오른쪽의 **붙여넣기 버튼**을 눌러요.
3. 입력칸 아래의 "입력한 키"에서 앞 7글자와 뒤 4글자가 맞는지 확인해요.
4. **키 저장**을 눌러요.

키가 `sk-ant-`로 시작하지 않으면 경고가 나와요. 맞는 키인지 확인해 보세요. 저장은 그래도 할 수 있어요.

키를 바꾸려면 새 키를 붙여넣고 **새 키로 바꾸기**를, 지우려면 **저장된 키 지우기**를 눌러요.

## 문제가 생겼을 때

| 증상 | 확인할 것 |
|---|---|
| 하루 정리가 실패해요 | Console에서 크레딧이 충전됐는지, 키가 만료되지 않았는지 확인하세요. |
| 키를 잃어버렸어요 | 키는 다시 볼 수 없어요. 새 키를 만들어 붙여넣으세요. |
| 키가 다른 사람에게 보였어요 | Console의 API keys 목록에서 그 키를 찾아 비활성화하거나 삭제하고, 새 키를 만드세요. |
| "키체인에 접근하지 못했어요" 오류가 나요 | 서명 없이 빌드한 시뮬레이터 빌드에서만 나요. 서명된 빌드에서는 나지 않아요. |
