const fs = require('node:fs');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const Zip = require('../.local-tools/node_modules/jszip');
const {DOMParser, XMLSerializer} = require('../.local-tools/node_modules/@xmldom/xmldom');
const {W, all, direct, text} = require('./figure-caption.cjs');
const input = 'thesis/Ban_thao_Chuong_1-4_v0.13_final.docx';
const output = 'thesis/Ban_thao_Chuong_1-4_v0.14.docx';
const weekly = 'thesis/Bao_cao_tuan_2026-12-02.docx';
const sourceHash = '7ae85ae3ffcc28dee7116011f5318bebf03d156346e2f09314addb29c8376aa7';
const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const parse = s => new DOMParser().parseFromString(s, 'application/xml');
const ser = n => new XMLSerializer().serializeToString(n);
const xml = s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const R = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const WP = 'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
const A = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const PIC = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const REL = 'http://schemas.openxmlformats.org/package/2006/relationships';
const header = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const figureSources = [
  ['game/evidence-local-match/target4/scene-1-final.png', 'Màn hình phía người chơi B hiển thị tỷ số 4–12 trong phép thử tự động hai AVD.'],
  ['game/evidence-local-match/deadline4/scene-1-final.png', 'Màn hình hòa 0–0 khi đồng hồ máy chủ kết thúc trận thử tự động hai AVD.'],
  ['game/evidence-hub-match/one-avd-manual/manual-result.png', 'Kết quả lượt thao tác trực tiếp trên một AVD với đối thủ Dart tự động.'],
  ['game/evidence-hub-match/dribble-demo/court.png', 'Cảnh sân, khu vực rổ và hai nhân vật trong phép thử tự động của bản dẫn bóng.'],
];
const sections = [
  ['4.3.7. Kết quả trận 1v1 cục bộ trên hai AVD', [
    'Hai AVD Android API 37 x86_64 chạy cùng APK và kết nối đến máy chủ Dart cục bộ. Kịch bản tự động điều khiển hai máy khách qua các bước sẵn sàng, thi đấu và nhận kết quả. Máy chủ mô phỏng luật và phát trạng thái theo thứ tự. Flutter Scene hiển thị pose nhân vật và vị trí bóng mà máy khách áp, còn giao diện Flutter hiển thị đồng hồ, tỷ số và kết quả.',
    'Trận kết thúc theo ngưỡng điểm có tỷ số 12–4 sau 114,937802 giây. Trong 61 cặp khung có cùng tick và revision, vị trí bóng và tỷ số khớp ở hai Scene. Mỗi Scene xử lý sáu hiệu ứng ghi điểm một lần. Hình 4.1 ghi màn kết quả phía người chơi B. Ở trận kế tiếp, máy chủ chốt hòa 0–0 sau đúng 180 giây theo đồng hồ đơn điệu. Có 97 cặp khung cùng tick và revision khớp vị trí bóng và tỷ số. Hình 4.2 ghi trạng thái kết quả khi hết giờ.',
    'Sau khi kết thúc, máy chủ từ chối lệnh nhảy từ cả hai máy khách trong hai kịch bản. Mốc 180 giây là thời điểm hết hạn có hiệu lực trên máy chủ. Phép đối chiếu sử dụng log trạng thái đã áp và ảnh kết quả, nên không định lượng độ trễ từ lúc chốt trận đến lúc màn hình hiển thị.',
  ], [0, 1]],
  ['4.3.8. Kết quả thao tác trực tiếp trên bản giữ bóng', [
    'Người thử điều khiển một AVD qua các nút giao diện, còn đối thủ là một tiến trình Dart tự động. Máy khách Android kết xuất cảnh bằng Flutter Scene. Đối thủ Dart nhận và đối chiếu dữ liệu trận. Người thử thắng 12–0 sau 118,677465 giây khi đạt ngưỡng điểm, sau đó dùng nút Về Menu để trở lại màn hình chính. Hình 4.3 ghi kết quả từ giao diện Android.',
    'Máy chủ chấp nhận một lần Block tại tick 2163 và trao quyền giữ bóng cho người thử tại tick 2226. Trong khoảng quan sát từ lần thả bóng của đối thủ đến khi đổi quyền, tỷ số giữ ở 2–0 và không phát sinh hiệu ứng ghi điểm. Trong cả trận, 126 cặp trạng thái cùng tick và revision khớp dữ liệu bóng và tỷ số. Sai khác giữa tọa độ bóng đọc lại từ Scene và dữ liệu đối thủ Dart nằm trong ngưỡng 0,0001 m.',
    'Tại 17 lần rời bóng đã đối chiếu, sai số giữa tay trong Scene và điểm xuất phát do máy chủ xác nhận bằng 0 m. Ngoài các lần rời bóng, 33 mẫu chạy giữ bóng có sai số giữa bàn tay và tâm bóng bằng 0 m. Số đo dựa trên tọa độ đọc từ node sau khi áp pose trong các mẫu đã ghi.',
  ], [2]],
  ['4.3.9. Kết quả bản dẫn bóng, sân và đặt lại vị trí', [
    'Bản dẫn bóng được kiểm bằng thao tác ADB qua giao diện trên một AVD với đối thủ Dart tự động. Flutter Scene kết xuất vạch sân, khu vực rổ và hai nhân vật mặc trang phục thể thao từ biến thể vật liệu của model Quaternius CC0. Biến thể giữ hệ xương, trọng số skin và các clip của model gốc. Hình 4.4 ghi cảnh thực thi với sân, model và các nút điều khiển.',
    'Khi nhân vật chạy có bóng, máy chủ thay đổi pose tay phải và độ cao tâm bóng theo nhịp 0,52 giây. Kiểm thử logic xác nhận tâm bóng xuống tới 0,12 m, bằng bán kính bóng tại sàn. Hai mẫu Scene khi bóng tách tay rõ có độ cao tâm khoảng 0,199 m và 0,626 m. Các mẫu AVD này ghi được đoạn bóng hạ thấp, còn mốc tiếp xúc được kiểm ở mức logic.',
    'Cú ném qua giao diện ghi 3 điểm. Tại tick rời bóng 756, tọa độ tay và tâm bóng trong Scene trùng điểm xuất phát của máy chủ trong mẫu đối chiếu. Sau khoảng chờ, máy chủ đổi quyền tại tick 924. Ở trạng thái Scene nhận tại tick 927, hai nhân vật ở vị trí ban đầu (−1, 0, 3) và (1, 0, 3). Kiểm thử logic đặt cả hai nhân vật lệch vị trí ban đầu trước khi kiểm ca đặt lại. Trong lượt AVD, chân người ném ở x ≈ −1,734 m khi thả bóng. Mười chín cặp trạng thái ghép được khớp tọa độ bóng và tỷ số.',
    'Kịch bản chủ động ngắt đối thủ sau khi kiểm cú ném và đổi lượt. Máy chủ chốt 3–0 theo luật rời trận và giao diện cho phép quay lại màn hình chính. Phép thử xác nhận tuyến thao tác ADB trên bản dẫn bóng. Kết quả thao tác trực tiếp tại mục 4.3.8 thuộc bản giữ bóng.',
  ], [3]],
];
function elem(d, tag, value) {
  const n = d.createElementNS(W, 'w:'+tag);
  if (value !== undefined) n.setAttributeNS(W,'w:val', value);
  return n;
}
function appendFragment(d, body, fragment, before) {
  const p = parse('<w:p xmlns:w="'+W+'" xmlns:r="'+R+'" xmlns:wp="'+WP+'" xmlns:a="'+A+'" xmlns:pic="'+PIC+'">'+fragment+'</w:p>').documentElement;
  body.insertBefore(d.importNode(p,true), before);
}
const font = '<w:rFonts w:ascii="Times New Roman" w:hAnsi="Times New Roman" w:eastAsia="Times New Roman" w:cs="Times New Roman"/>';
const spacing = '<w:spacing w:before="120" w:line="312" w:lineRule="auto"/>';
async function main() {
  const source = fs.readFileSync(input);
  assert.equal(sha(source), sourceHash);
  assert(!fs.existsSync(output), 'Already exists: '+output);
  if (fs.existsSync(weekly)) assert.equal(sha(fs.readFileSync(weekly)), '7fad8d51c52ab1bee1783a734e765e8913c0e151f54471603e5cb9b8649f103b');
  const z = await Zip.loadAsync(source);
  const d = parse(await z.file('word/document.xml').async('string'));
  const rel = parse(await z.file('word/_rels/document.xml.rels').async('string'));
  const body = all(d,'body')[0];
  const bodyChildren = () => Array.from(body.childNodes).filter(n=>n.nodeType === 1);
  const originals = bodyChildren();
  const find = prefix => {
    const p = originals.find(n=>n.namespaceURI===W && n.localName==='p' && text(n).startsWith(prefix));
    assert(p,prefix);
    return p;
  };
  const start = find('CHƯƠNG 4. KIỂM THỬ'), end = find('TÀI LIỆU THAM KHẢO');
  const before = originals.slice(0,originals.indexOf(start)).map(ser);
  const after = originals.slice(originals.indexOf(end)).map(ser);
  const limit = find('4.4. GIỚI HẠN ĐÁNH GIÁ');
  const normal = find('Phạm vi đánh giá ứng dụng tập offline');
  const heading = find('4.3.6. Kết quả');
  function replace(prefix, value) {
    const ts = all(find(prefix),'t');
    ts[0].textContent = value;
    for (const t of ts.slice(1)) t.textContent = '';
  }
  replace('Chương này tổng hợp kết quả kiểm tra', 'Chương này trình bày kết quả của ứng dụng tập bóng rổ offline, bộ bài thực hành Scene và các phiên thử trận 1v1 cục bộ. Các phiên thử 1v1 gồm hai Scene Android điều khiển tự động, một lượt thao tác trực tiếp trên AVD với đối thủ Dart và một lượt tự động trên bản có dẫn bóng. Mỗi phép thử được đối chiếu theo môi trường, phiên bản và mức bằng chứng tương ứng.');
  replace('Giao diện runtime phục vụ các thao tác của ứng dụng tập', 'Ảnh trong mục 4.3 minh họa giao diện thực thi tại các thời điểm đã chụp. Các phép thử 1v1 diễn ra với máy chủ cục bộ. Cặp Scene và đối thủ Dart đối chiếu trạng thái của một máy khách có kết xuất với một tiến trình nhận dữ liệu. Số cặp trạng thái, sai số tọa độ và mốc hết giờ chỉ mô tả các mẫu ghi được trong môi trường nêu trên.');
  function para(template,value) {
    const p=elem(d,'p'), r=elem(d,'r'), t=elem(d,'t');
    const pp=direct(template,'pPr'), rp=direct(all(template,'r')[0],'rPr');
    if(pp)p.appendChild(pp.cloneNode(true));
    if(rp)r.appendChild(rp.cloneNode(true));
    t.textContent=value; r.appendChild(t); p.appendChild(r);
    body.insertBefore(p,limit);
  }
  function figure(index) {
    const [filename,title]=figureSources[index], number=index+1;
    const png=fs.readFileSync(filename);
    assert.equal(png.subarray(1,4).toString(),'PNG');
    const id='rIdV014Figure'+number, name='v014-figure-'+number+'.png';
    const r=rel.createElementNS(REL,'Relationship');
    r.setAttribute('Id',id);
    r.setAttribute('Type',R+'/image');
    r.setAttribute('Target','media/'+name);
    rel.documentElement.appendChild(r);
    z.file('word/media/'+name,png);
    const ratio=png.readUInt32BE(16)/png.readUInt32BE(20);
    const cx=Math.min(5100000,Math.round(3000000*ratio)), cy=Math.round(cx/ratio);
    const dims=' cx="'+cx+'" cy="'+cy+'"';
    appendFragment(d,body,'<w:pPr><w:keepNext/>'+spacing+'<w:jc w:val="center"/></w:pPr><w:r><w:drawing>'+
      '<wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent'+dims+'/><wp:docPr id="'+(14000+number)+'" name="'+name+'"/>'+
      '<a:graphic><a:graphicData uri="'+PIC+'"><pic:pic><pic:nvPicPr><pic:cNvPr id="'+(14000+number)+'" name="'+name+'"/><pic:cNvPicPr/></pic:nvPicPr>'+
      '<pic:blipFill><a:blip r:embed="'+id+'"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'+
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext'+dims+'/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'+
      '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>',limit);
    appendFragment(d,body,'<w:pPr>'+spacing+'<w:jc w:val="center"/></w:pPr>'+
      '<w:r><w:rPr>'+font+'<w:b/><w:i/><w:sz w:val="26"/><w:u w:val="single"/></w:rPr><w:t>Hình 4.'+number+'</w:t></w:r>'+
      '<w:r><w:rPr>'+font+'<w:b w:val="0"/><w:i w:val="0"/><w:sz w:val="26"/><w:u w:val="none"/></w:rPr><w:t>: '+xml(title)+'</w:t></w:r>',limit);
  }
  for(const [name,paragraphs,figures] of sections){
    para(heading,name);
    for(const t of paragraphs)para(normal,t);
    for(const i of figures)figure(i);
  }
  const current=bodyChildren();
  assert.deepEqual(current.slice(0,current.indexOf(start)).map(ser),before);
  assert.deepEqual(current.slice(current.indexOf(end)).map(ser),after);
  assert.equal(all(d,'drawing').length,42);
  z.file('word/document.xml',ser(d));
  z.file('word/_rels/document.xml.rels',ser(rel));
  fs.writeFileSync(output,await z.generateAsync({type:'nodebuffer',compression:'DEFLATE'}));

  const report = new Zip();
  const T = 'http://schemas.openxmlformats.org/package/2006/content-types';
  report.file('[Content_Types].xml',header+'<Types xmlns="'+T+'"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>');
  report.file('_rels/.rels',header+'<Relationships xmlns="'+REL+'"><Relationship Id="rId1" Type="'+R+'/officeDocument" Target="word/document.xml"/></Relationships>');
  const blocks = [
    [true,'Báo cáo tuần ngày 02/12/2026'],
    [false,'Đề tài Bóng rổ đối kháng 3D với Flutter Scene'],
    [true,'Việc đã làm'],
    [false,'Hoàn thiện luồng tạo phòng, sẵn sàng, chơi, xem kết quả và về màn hình chính. Bổ sung dẫn bóng theo nhịp máy chủ, đặt lại hai nhân vật về vị trí ban đầu khi đổi lượt, vạch sân và trang phục thể thao trên model có rig. Cập nhật Chương 4 bằng kết quả và ảnh chạy thực tế.'],
    [true,'Kết quả'],
    [false,'Hai AVD tự động ghi nhận trận 12–4 theo ngưỡng điểm và trận hòa 0–0 sau 180 giây. Lượt thao tác trực tiếp trên bản giữ bóng với một AVD và đối thủ Dart kết thúc 12–0, có một cú Block được máy chủ chấp nhận. Bản dẫn bóng qua ADB ghi cú ném 3 điểm và xác nhận hai vị trí ban đầu sau đổi lượt.'],
    [true,'Nội dung trình bày'],
    [false,'Trình bày tuyến từ phòng đến kết quả bằng ảnh và clip. Giải thích cách máy chủ xác nhận pose, vị trí bóng và điểm, rồi máy khách áp dữ liệu vào Scene. Dùng ca Block và đặt lại vị trí để minh họa các mốc chuyển trạng thái.'],
    [true,'Giới hạn'],
    [false,'Các lượt chạy dùng AVD và máy chủ cục bộ. Kết quả thao tác tay thuộc bản giữ bóng. Bản dẫn bóng mới được kiểm qua ADB và đối thủ Dart. Mốc bóng chạm sân được xác nhận bằng kiểm thử logic.'],
    [true,'Việc tuần tới'],
    [false,'Tiếp thu góp ý về Chương 4 và cách trình bày bằng chứng. Sau buổi báo cáo, thử thao tác tay có kiểm soát trên bản dẫn bóng và ghi riêng mức độ phản hồi, nhịp dẫn và chuyển tiếp sang ném.'],
  ];
  const ps=blocks.map(([bold,s],i)=>'<w:p><w:pPr><w:spacing w:before="120" w:after="0" w:line="312" w:lineRule="auto"/>'+
    (bold?'<w:keepNext/>':'')+(i===0?'<w:jc w:val="center"/>':'')+'</w:pPr><w:r><w:rPr>'+font+
    (bold?'<w:b/>':'')+'<w:sz w:val="'+(i===0?32:26)+'"/></w:rPr><w:t>'+xml(s)+'</w:t></w:r></w:p>').join('');
  report.file('word/document.xml',header+'<w:document xmlns:w="'+W+'"><w:body>'+ps+'<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1417" w:bottom="1134" w:left="1417"/></w:sectPr></w:body></w:document>');
  if (!fs.existsSync(weekly)) fs.writeFileSync(weekly,await report.generateAsync({type:'nodebuffer',compression:'DEFLATE'}));
  assert.equal(sha(fs.readFileSync(input)),sourceHash);
  console.log(JSON.stringify({input,sourceHash,output,outputHash:sha(fs.readFileSync(output)),weekly,weeklyHash:sha(fs.readFileSync(weekly)),unchangedBodyElements:before.length+after.length,figures:4},null,2));
}
main().catch(e=>{console.error(e);process.exitCode=1;});
