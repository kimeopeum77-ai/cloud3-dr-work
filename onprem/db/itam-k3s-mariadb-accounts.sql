-- itam k3s 3노드(3차 C-2, 2026-10-21) — GLPI · OCS 파드는 SNAT 없이 노드 주소(192.168.10.21 ~ .23)로 MaxScale(50.11:3306)에 온다.
-- MaxScale 은 클라이언트 주소로 계정을 고르므로, 앱 주소 계정(glpiuser@.11 · ocs@.12)과 같은 비밀번호 · 같은 권한의 계정을 노드 주소로 만든다.
--
-- 어디서: MariaDB 쓰기 노드(지금 db-a)에서 root 로 한 번 — 복제로 db-b 에 넘어간다
--   docker exec -i mariadb sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD"' < itam-k3s-mariadb-accounts.sql
-- 비밀번호는 기존 계정의 해시를 그대로 옮긴다 — 이 파일에는 비밀 값이 없다. 다시 돌려도 된다(IF NOT EXISTS)
-- 앱을 모두 옮긴 뒤 옛 계정(glpiuser@192.168.10.11 · ocs@192.168.10.12)은 지운다

DELIMITER //
CREATE OR REPLACE PROCEDURE mysql.itam_k3s_copy_account(IN u VARCHAR(80), IN src VARCHAR(60), IN dst VARCHAR(60))
BEGIN
  SET @h = (SELECT JSON_VALUE(Priv, '$.authentication_string') FROM mysql.global_priv WHERE User = u AND Host = src);
  IF @h IS NULL OR @h = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = '원본 계정이 없거나 비밀번호가 비어 있다';
  END IF;
  SET @s = CONCAT('CREATE USER IF NOT EXISTS ', QUOTE(u), '@', QUOTE(dst), ' IDENTIFIED BY PASSWORD ', QUOTE(@h));
  PREPARE st FROM @s; EXECUTE st; DEALLOCATE PREPARE st;
  SET @h = NULL, @s = NULL;
END //
DELIMITER ;

CALL mysql.itam_k3s_copy_account('glpiuser', '192.168.10.11', '192.168.10.21');
CALL mysql.itam_k3s_copy_account('glpiuser', '192.168.10.11', '192.168.10.22');
CALL mysql.itam_k3s_copy_account('glpiuser', '192.168.10.11', '192.168.10.23');
CALL mysql.itam_k3s_copy_account('ocs', '192.168.10.12', '192.168.10.21');
CALL mysql.itam_k3s_copy_account('ocs', '192.168.10.12', '192.168.10.22');
CALL mysql.itam_k3s_copy_account('ocs', '192.168.10.12', '192.168.10.23');
DROP PROCEDURE mysql.itam_k3s_copy_account;

-- 권한 — 앱 주소 계정과 같다(2026-10-21 SHOW GRANTS)
GRANT ALL PRIVILEGES ON `glpidb`.* TO 'glpiuser'@'192.168.10.21', 'glpiuser'@'192.168.10.22', 'glpiuser'@'192.168.10.23';
GRANT ALL PRIVILEGES ON `ocsweb`.* TO 'glpiuser'@'192.168.10.21', 'glpiuser'@'192.168.10.22', 'glpiuser'@'192.168.10.23';
GRANT ALL PRIVILEGES ON `ocsweb`.* TO 'ocs'@'192.168.10.21', 'ocs'@'192.168.10.22', 'ocs'@'192.168.10.23';

-- 확인(비밀번호 해시는 보이지 않는다)
SELECT User, Host, JSON_VALUE(Priv, '$.plugin') AS plugin FROM mysql.global_priv
 WHERE User IN ('glpiuser', 'ocs') AND Host LIKE '192.168.10.%' ORDER BY User, Host;
