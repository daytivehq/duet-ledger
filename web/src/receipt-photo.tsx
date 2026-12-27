import { useState } from "react";
import { msg } from "./i18n";
import { ErrorText, Modal } from "./ui";

export function ReceiptImage({
  src,
  alt,
  openPhoto,
}: {
  src: string;
  alt: string;
  openPhoto?: (src: string) => void;
}) {
  const photo = <img src={src} alt={alt} />;
  // Android WebView handles a new tab as navigation away from the ledger.
  return openPhoto ? (
    <button
      type="button"
      className="receipt-thumbnail"
      onClick={() => openPhoto(src)}
    >
      {photo}
    </button>
  ) : (
    <a href={src} target="_blank" rel="noopener noreferrer">
      {photo}
    </a>
  );
}

export function ReceiptViewer({
  src,
  close,
}: {
  src: string;
  close: () => void;
}) {
  const [enlarged, setEnlarged] = useState(false);
  const [failed, setFailed] = useState(false);
  return (
    <Modal
      title={msg("영수증 미리보기")}
      className="receipt-viewer"
      onClose={close}
    >
      {failed ? (
        <ErrorText
          error={msg("사진을 불러오지 못했어요. 서버 연결을 확인하고 다시 열어 주세요.")}
        />
      ) : (
        <button
          type="button"
          className={enlarged ? "receipt-zoom enlarged" : "receipt-zoom"}
          aria-label={enlarged ? msg("화면에 맞추기") : msg("사진 확대")}
          onClick={() => setEnlarged(!enlarged)}
        >
          <img
            src={src}
            alt={msg("첨부 영수증")}
            onError={() => setFailed(true)}
          />
        </button>
      )}
    </Modal>
  );
}
