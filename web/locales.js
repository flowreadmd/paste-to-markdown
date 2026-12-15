// UI, search copy, FAQ and demo content share a single translation per locale.
const fields = 'name|lead|sub|title|paste|hint|try|answer|table|article|clear|save|copy|view|expand|back|pitch|mac|done|loss|copied|manual|error|theme|faq|help|privacy|privateAnswer|note|question|example|route|distance|lake|forest'.split('|');
export const languages = {};
function add(code, ...rows) {
  const words = rows.join('|').split('|');
  if (words.length !== fields.length || words.some(x => !x)) throw Error(code);
  languages[code] = Object.fromEntries(fields.map((key,i)=>[key,words[i]]));
}
add('zh','简体中文|在线转 Markdown|复制 AI 回答、网页或 Word 文档，保留标题、列表、表格和代码。|在线转 Markdown - 网页、Word 表格与 ChatGPT 回答转换器',
'从剪贴板粘贴|在这里粘贴内容|试试示例|AI 回答|表格|网页|重新粘贴|下载 .md|复制 Markdown|阅读预览|在 Reader 中打开|返回编辑',
'用 ⇧⌘V 把下一段回答收藏到 Mac。|下载 Mac 版|已转换|部分格式可能丢失|已复制|请使用系统菜单或快捷键。|请先复制一段文字再粘贴。|切换主题',
'怎样把 ChatGPT、网页或 Word 表格转成 Markdown？|选中 ChatGPT、Claude 或 Gemini 回答的正文，或在 Word 中选中表格，复制后粘贴到上方。Flow Paste 将剪贴板中的 HTML 转为 Markdown，无需上传 .docx 文件。对照预览修改后，复制或下载 .md 文件。若只得到纯文本，试试直接选中原文复制，已丢失的格式无法还原。|粘贴的内容会上传吗？|不会。转换在浏览器内完成，请在关闭页面前复制或下载 Markdown。',
'怎样记好一篇笔记？|从一个问题开始|用一个例子说明|路线|距离|环湖|穿林');
add('en','English|Convert to Markdown|Paste AI answers, web pages or Word documents. Keep headings, lists, tables and code.|HTML to Markdown Converter for ChatGPT, Web Pages and Word',
'Paste from clipboard|Paste your content here|Try an example|AI answer|Table|Web page|Start over|Download .md|Copy Markdown|Preview|Open in Reader|Back to editor',
'Save answers on your Mac with ⇧⌘V.|Get Flow for Mac|Converted|Check formatting|Copied|Use the system menu or keyboard shortcut.|Copy some text and try again.|Switch theme',
'How do I convert ChatGPT answers, web pages or Word tables to Markdown?|Select the formatted answer in ChatGPT, Claude or Gemini, or select cells in Word. Copy and paste the selection above. Flow Paste converts clipboard HTML to Markdown without a .docx upload. Check the preview, then copy or download the .md file. If a copy button returns plain text, select the original content directly. Lost formatting cannot be recovered.|Is my content uploaded?|No. Conversion runs in your browser. Save your work before closing the page.',
'How to take better notes|Start with a question|Include an example|Route|Distance|Lake|Forest');
add('zh-Hant','繁體中文|線上轉 Markdown|貼上 AI 回覆、網頁或 Word 文件，保留標題、清單、表格與程式碼。|線上轉 Markdown - 免費網頁、Word、表格與 AI 回覆轉換工具',
'從剪貼簿貼上|在這裡貼上內容|試試範例|AI 回覆|表格|網頁|重新貼上|下載 .md|複製 Markdown|預覽|在 Reader 開啟|返回編輯',
'按 ⇧⌘V 將回覆收藏到 Mac。|下載 Mac 版|已轉換|請檢查格式|已複製|請使用系統選單或快速鍵。|請先複製文字。|切換主題',
'如何將 ChatGPT 回覆、網頁或 Word 表格轉成 Markdown？|選取原文並複製，貼到上方。預覽後可複製 Markdown 或下載 .md。純文字可能已失去原本的格式。|內容會上傳嗎？|不會，轉換在瀏覽器內完成。請在關閉頁面前儲存。',
'如何做好筆記？|先提出一個問題|舉一個例子|路線|距離|環湖|森林');
add('ja','日本語|Markdown に変換|AI の回答、ウェブページ、Word 文書を貼り付けて、見出しやリスト、表、コードを残せます。|オンライン Markdown 変換ツール｜Web・Word・表・AI の回答を無料で変換',
'クリップボードから貼り付け|ここに貼り付け|変換例|AI の回答|表|ウェブ記事|やり直す|.md を保存|Markdown をコピー|プレビュー|Reader で開く|編集に戻る',
'⇧⌘V で回答を Mac に保存。|Mac 版を入手|変換完了|書式を確認してください|コピーしました|メニューまたはショートカットを使ってください。|テキストをコピーしてください。|テーマを切り替え',
'ChatGPT の回答や Word の表を Markdown に変換するには？|元の内容を選択してコピーし、上に貼り付けます。確認後にコピーするか .md で保存します。プレーンテキストでは書式が失われることがあります。|内容は送信されますか？|いいえ。ブラウザ内で変換します。ページを閉じる前に保存してください。',
'ノートの取り方|問いから始める|例を添える|コース|距離|湖|森');
add('ko','한국어|Markdown 변환기|AI 답변, 웹페이지, Word 문서를 붙여 넣으면 제목, 목록, 표와 코드가 유지됩니다.|온라인 무료 Markdown 변환기 - 웹페이지, Word, 표, AI 답변',
'클립보드에서 붙여넣기|여기에 붙여넣기|예시 보기|AI 답변|표|웹페이지|다시 시작|.md 다운로드|Markdown 복사|미리보기|Reader에서 열기|편집으로 돌아가기',
'⇧⌘V로 Mac에 답변을 저장하세요.|Mac용 다운로드|변환 완료|서식을 확인하세요|복사 완료|시스템 메뉴 또는 단축키를 사용하세요.|텍스트를 복사한 후 다시 시도하세요.|테마 전환',
'ChatGPT 답변이나 Word 표를 Markdown으로 변환하려면?|원문을 선택해 복사한 뒤 위에 붙여 넣으세요. 확인 후 복사하거나 .md로 저장하세요. 일반 텍스트에는 서식이 없을 수 있습니다.|내용이 업로드되나요?|아니요. 브라우저에서 변환합니다. 창을 닫기 전에 저장하세요.',
'노트 정리법|질문으로 시작하기|예시 추가하기|경로|거리|호수|숲');
add('fr','Français|Convertir en Markdown|Collez une réponse IA, une page web ou du texte Word en conservant titres, listes, tableaux et code.|Convertisseur Markdown gratuit en ligne – Word, web, tableaux et IA',
'Coller le contenu|Collez votre texte ici|Exemples|Réponse IA|Tableau|Page web|Recommencer|Télécharger .md|Copier le Markdown|Aperçu|Ouvrir dans Reader|Retour',
'Gardez vos réponses sur Mac avec ⇧⌘V.|Obtenir Flow pour Mac|Conversion terminée|Vérifiez la mise en forme|Copié|Utilisez le menu ou le raccourci clavier.|Copiez du texte et réessayez.|Changer de thème',
'Comment convertir une réponse ChatGPT ou un tableau Word en Markdown ?|Copiez la sélection et collez-la ici. Vérifiez le résultat, puis copiez-le ou téléchargez le fichier .md. Le texte brut peut avoir perdu sa mise en forme.|Mon texte est-il envoyé en ligne ?|Non. La conversion se fait dans le navigateur. Enregistrez avant de fermer la page.',
'Prendre de meilleures notes|Commencer par une question|Ajouter un exemple|Parcours|Distance|Lac|Forêt');
add('de','Deutsch|In Markdown umwandeln|KI-Antworten, Webseiten oder Word-Texte einfügen. Überschriften, Listen, Tabellen und Code bleiben erhalten.|Kostenloser Online-Markdown-Konverter für Word, Webseiten, Tabellen und KI',
'Aus Zwischenablage einfügen|Inhalt hier einfügen|Beispiele|KI-Antwort|Tabelle|Webseite|Neu starten|.md speichern|Markdown kopieren|Vorschau|In Reader öffnen|Zurück',
'Mit ⇧⌘V auf dem Mac speichern.|Flow für Mac laden|Konvertiert|Formatierung prüfen|Kopiert|Menü oder Tastenkürzel verwenden.|Bitte zuerst Text kopieren.|Design wechseln',
'Wie wandle ich ChatGPT-Antworten oder Word-Tabellen in Markdown um?|Auswahl kopieren und oben einfügen. Ergebnis prüfen und kopieren oder als .md speichern. Bei reinem Text fehlen eventuell Formatierungen.|Werden Inhalte hochgeladen?|Nein. Die Umwandlung erfolgt im Browser. Vor dem Schließen speichern.',
'Bessere Notizen|Mit einer Frage beginnen|Ein Beispiel ergänzen|Route|Strecke|See|Wald');
add('es','Español|Convertir a Markdown|Pega respuestas de IA, páginas web o texto de Word y conserva títulos, listas, tablas y código.|Conversor gratuito a Markdown en línea para Word, páginas web, tablas e IA',
'Pegar del portapapeles|Pega el contenido aquí|Ejemplos|Respuesta de IA|Tabla|Página web|Reiniciar|Descargar .md|Copiar Markdown|Vista previa|Abrir en Reader|Volver',
'Guarda respuestas en tu Mac con ⇧⌘V.|Descargar para Mac|Convertido|Revisa el formato|Copiado|Usa el menú o el atajo de teclado.|Copia un texto e inténtalo de nuevo.|Cambiar tema',
'¿Cómo convierto respuestas de ChatGPT o tablas de Word a Markdown?|Copia el contenido y pégalo arriba. Revisa el resultado y cópialo o descarga el archivo .md. El texto plano puede perder el formato.|¿Se sube mi contenido?|No. La conversión se realiza en el navegador. Guarda antes de cerrar.',
'Cómo tomar mejores notas|Empieza con una pregunta|Añade un ejemplo|Ruta|Distancia|Lago|Bosque');
add('pt','Português|Converter em Markdown|Cole respostas de IA, páginas da web ou texto do Word e mantenha títulos, listas, tabelas e código.|Conversor gratuito de Markdown online para Word, páginas web, tabelas e IA',
'Colar da área de transferência|Cole o conteúdo aqui|Exemplos|Resposta de IA|Tabela|Página web|Recomeçar|Baixar .md|Copiar Markdown|Prévia|Abrir no Reader|Voltar',
'Salve respostas no Mac com ⇧⌘V.|Baixar para Mac|Convertido|Verifique o formato|Copiado|Use o menu ou o atalho do teclado.|Copie um texto e tente novamente.|Mudar tema',
'Como converter respostas do ChatGPT ou tabelas do Word em Markdown?|Copie a seleção e cole acima. Confira o resultado e copie ou baixe o arquivo .md. Texto simples pode perder a formatação.|Meu conteúdo é enviado?|Não. A conversão ocorre no navegador. Salve antes de fechar.',
'Como fazer boas anotações|Comece com uma pergunta|Inclua um exemplo|Rota|Distância|Lago|Floresta');
add('it','Italiano|Converti in Markdown|Incolla risposte IA, pagine web o testo da Word mantenendo titoli, elenchi, tabelle e codice.|Convertitore Markdown online gratuito per Word, pagine web, tabelle e IA',
'Incolla dagli appunti|Incolla qui il contenuto|Esempi|Risposta IA|Tabella|Pagina web|Ricomincia|Scarica .md|Copia Markdown|Anteprima|Apri in Reader|Indietro',
'Salva le risposte sul Mac con ⇧⌘V.|Scarica per Mac|Convertito|Controlla il formato|Copiato|Usa il menu o la scorciatoia da tastiera.|Copia del testo e riprova.|Cambia tema',
'Come convertire risposte ChatGPT o tabelle Word in Markdown?|Copia la selezione e incollala qui sopra. Controlla il risultato e copialo o scarica il file .md. Il testo semplice può perdere la formattazione.|Il contenuto viene caricato online?|No. La conversione avviene nel browser. Salva prima di chiudere.',
'Come prendere appunti|Inizia con una domanda|Aggiungi un esempio|Percorso|Distanza|Lago|Bosco');
add('ru','Русский|Конвертер Markdown|Вставьте ответ ИИ, веб-страницу или текст Word. Заголовки, списки, таблицы и код сохранятся.|Бесплатный онлайн-конвертер в Markdown для Word, веб-страниц, таблиц и ИИ',
'Вставить из буфера|Вставьте текст сюда|Примеры|Ответ ИИ|Таблица|Статья|Заново|Скачать .md|Копировать Markdown|Просмотр|Открыть в Reader|Назад',
'Сохраняйте ответы на Mac с помощью ⇧⌘V.|Скачать для Mac|Готово|Проверьте форматирование|Скопировано|Используйте меню или сочетание клавиш.|Скопируйте текст и повторите.|Сменить тему',
'Как перевести ответ ChatGPT или таблицу Word в Markdown?|Скопируйте фрагмент и вставьте выше. Проверьте результат и скопируйте его или скачайте файл .md. В обычном тексте форматирование может отсутствовать.|Текст отправляется на сервер?|Нет. Обработка идёт в браузере. Сохраните результат перед закрытием.',
'Как вести заметки|Начните с вопроса|Добавьте пример|Маршрут|Длина|Озеро|Лес');
add('nl','Nederlands|Omzetten naar Markdown|Plak AI-antwoorden, webpagina’s of Word-tekst en behoud koppen, lijsten, tabellen en code.|Gratis online Markdown-converter voor Word, webpagina’s, tabellen en AI',
'Plakken uit klembord|Plak hier je tekst|Voorbeelden|AI-antwoord|Tabel|Webpagina|Opnieuw|Download .md|Markdown kopiëren|Voorbeeld|Open in Reader|Terug',
'Bewaar antwoorden op je Mac met ⇧⌘V.|Download voor Mac|Omgezet|Controleer de opmaak|Gekopieerd|Gebruik het menu of de sneltoets.|Kopieer eerst wat tekst.|Thema wisselen',
'Hoe zet ik ChatGPT-antwoorden of Word-tabellen om naar Markdown?|Kopieer je selectie en plak die hierboven. Controleer de tekst en kopieer deze of download het .md-bestand. Platte tekst kan opmaak missen.|Wordt mijn tekst geüpload?|Nee. De omzetting gebeurt in je browser. Sla het resultaat op voordat je afsluit.',
'Betere notities maken|Begin met een vraag|Geef een voorbeeld|Route|Afstand|Meer|Bos');
add('pl','Polski|Konwertuj na Markdown|Wklej odpowiedzi AI, strony WWW lub tekst z Worda. Zachowaj nagłówki, listy, tabele i kod.|Darmowy konwerter Markdown online do tekstu z Worda, stron WWW, tabel i AI',
'Wklej ze schowka|Wklej treść tutaj|Przykłady|Odpowiedź AI|Tabela|Strona WWW|Od nowa|Pobierz .md|Kopiuj Markdown|Podgląd|Otwórz w Reader|Wróć',
'Zapisuj odpowiedzi na Macu za pomocą ⇧⌘V.|Pobierz na Maca|Gotowe|Sprawdź formatowanie|Skopiowano|Użyj menu lub skrótu klawiszowego.|Skopiuj tekst i spróbuj ponownie.|Zmień motyw',
'Jak zamienić odpowiedź ChatGPT lub tabelę z Worda na Markdown?|Skopiuj fragment i wklej go powyżej. Sprawdź wynik i skopiuj go lub pobierz plik .md. Zwykły tekst może utracić formatowanie.|Czy tekst jest wysyłany na serwer?|Nie. Konwersja odbywa się w przeglądarce. Zapisz wynik przed zamknięciem.',
'Jak robić notatki|Zacznij od pytania|Dodaj przykład|Trasa|Dystans|Jezioro|Las');
add('tr','Türkçe|Markdown’a dönüştür|Yapay zekâ yanıtlarını, web sayfalarını veya Word metnini yapıştırın. Başlıklar, listeler, tablolar ve kod korunsun.|Ücretsiz çevrimiçi Markdown dönüştürücü – Word, web, tablo ve yapay zekâ',
'Panodan yapıştır|İçeriği buraya yapıştırın|Örnekler|YZ yanıtı|Tablo|Web sayfası|Baştan başla|.md indir|Markdown kopyala|Önizleme|Reader ile aç|Geri',
'⇧⌘V ile Mac’e kaydedin.|Mac için indir|Dönüştürüldü|Biçimi kontrol edin|Kopyalandı|Menüyü veya kısayolu kullanın.|Bir metin kopyalayıp tekrar deneyin.|Temayı değiştir',
'ChatGPT yanıtları veya Word tabloları Markdown’a nasıl dönüştürülür?|Seçimi kopyalayıp yukarıya yapıştırın. Sonucu kontrol edip kopyalayın veya .md olarak indirin. Düz metinde biçim kaybolabilir.|İçerik yüklenir mi?|Hayır. Dönüştürme tarayıcınızda yapılır. Kapatmadan önce kaydedin.',
'Not alma yöntemleri|Bir soruyla başlayın|Örnek ekleyin|Rota|Mesafe|Göl|Orman');
add('id','Bahasa Indonesia|Ubah ke Markdown|Tempel jawaban AI, halaman web, atau teks Word dengan mempertahankan judul, daftar, tabel, dan kode.|Konverter Markdown online gratis untuk Word, web, tabel, dan jawaban AI',
'Tempel dari papan klip|Tempel konten di sini|Contoh|Jawaban AI|Tabel|Artikel|Ulangi|Unduh .md|Salin Markdown|Pratinjau|Buka di Reader|Kembali',
'Simpan jawaban di Mac dengan ⇧⌘V.|Unduh untuk Mac|Selesai|Periksa format|Disalin|Gunakan menu atau pintasan papan ketik.|Salin teks dan coba lagi.|Ganti tema',
'Bagaimana cara mengubah jawaban ChatGPT atau tabel Word ke Markdown?|Salin bagian yang dipilih lalu tempel di atas. Periksa hasilnya, salin atau unduh berkas .md. Teks biasa mungkin kehilangan format.|Apakah konten diunggah?|Tidak. Konversi dilakukan di peramban. Simpan sebelum menutup halaman.',
'Cara mencatat|Mulai dengan pertanyaan|Berikan contoh|Rute|Jarak|Danau|Hutan');
add('vi','Tiếng Việt|Chuyển sang Markdown|Dán câu trả lời AI, trang web hoặc văn bản Word và giữ lại tiêu đề, danh sách, bảng và mã nguồn.|Chuyển Word, trang web, bảng và câu trả lời AI sang Markdown trực tuyến miễn phí',
'Dán từ bộ nhớ tạm|Dán nội dung vào đây|Ví dụ|Trả lời AI|Bảng|Bài viết|Làm lại|Tải .md|Sao chép Markdown|Xem trước|Mở trong Reader|Quay lại',
'Lưu câu trả lời trên Mac bằng ⇧⌘V.|Tải cho Mac|Đã chuyển|Kiểm tra định dạng|Đã sao chép|Dùng menu hoặc phím tắt.|Sao chép văn bản rồi thử lại.|Đổi giao diện',
'Làm sao chuyển câu trả lời ChatGPT hoặc bảng Word sang Markdown?|Sao chép phần đã chọn và dán vào ô trên. Kiểm tra rồi sao chép hoặc tải tệp .md. Văn bản thuần có thể mất định dạng.|Nội dung có bị tải lên không?|Không. Trình duyệt xử lý tại chỗ. Hãy lưu trước khi đóng trang.',
'Cách ghi chú|Bắt đầu bằng câu hỏi|Thêm ví dụ|Tuyến|Khoảng cách|Hồ|Rừng');
