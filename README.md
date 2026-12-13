# OVN SDN Lab

Bài lab triển khai Open Virtual Network (OVN) và Open vSwitch (OVS) trên ba máy ảo Ubuntu. Part 1 đăng ký chassis, Part 2 tạo overlay Geneve, Part 3 triển khai routing và NAT, Part 4 cấu hình ACL, Part 5 triển khai DHCP và cân bằng tải L4. Repository có script khôi phục các môi trường đã hoàn thành đến Part 3, 4 hoặc 5 sau khi import hoặc khởi động lại.

## 1. Chuẩn bị môi trường

1. Cài VirtualBox và import các máy ảo Ubuntu từ bộ OVA Part 1 được cung cấp qua Google Drive. Sử dụng tài khoản `sdn` có quyền `sudo`.
2. Tạo mạng Host-only với địa chỉ `192.168.56.1/24` và tắt DHCP của VirtualBox trên mạng này.
3. Trên mỗi máy ảo, đặt **Adapter 1** ở chế độ NAT và **Adapter 2** nối vào cùng mạng Host-only. Khởi động cả ba máy và kiểm tra hostname cùng IP Host-only theo bảng sau.

| Hostname | IP Host-only | Vai trò |
| --- | --- | --- |
| `central` | `192.168.56.10` | Chạy OVN Northbound và Southbound |
| `host1` | `192.168.56.11` | Chạy workload `vm1` và `vm3` |
| `host2` | `192.168.56.12` | Chạy workload `vm2` và `vm4` |

Mở một cửa sổ PowerShell cho mỗi máy và dùng IP trong bảng để kết nối SSH, ví dụ `ssh sdn@192.168.56.10` cho `central`.

Trên cả ba máy Ubuntu, cài Git nếu cần, rồi clone repository từ thư mục home. Nếu repository ở chế độ riêng tư, dùng tài khoản GitHub đã được cấp quyền truy cập.

```bash
sudo apt update
sudo apt install -y git
cd ~
git clone https://github.com/n0thing2c/SDN-Project.git
cd SDN-Project
```

Chạy các script bên dưới từ thư mục `~/SDN-Project` trên máy được chỉ định.

## 2. Part 1 — Đăng ký chassis OVN

Chạy trên cả ba máy. Script dùng hostname để chọn IP đóng gói Geneve và cấu hình `ovn-controller` kết nối đến cơ sở dữ liệu Southbound trên `central` qua TCP `6642`.

```bash
bash scripts/part1/configure-chassis.sh
```

Sau đó, chạy `sudo ovn-sbctl show` trên `central` và kiểm tra có đủ ba chassis `central`, `host1` và `host2`.

## 3. Part 2 — Tạo logical switch và kiểm tra Geneve

Chạy từng lệnh theo thứ tự trong bảng, trên đúng máy tương ứng. Hai workload là Linux network namespace, mỗi namespace gắn với một cổng logic của switch `ls1` qua bridge `br-int`.

| Máy | Lệnh | Kết quả |
| --- | --- | --- |
| `central` | `bash scripts/part2/setup-central.sh` | Tạo `ls1` và hai cổng logic `ls1-vm1`, `ls1-vm2` |
| `host1` | `bash scripts/part2/setup-host1.sh` | Tạo `vm1` với IP `10.0.1.10/24` và gắn vào `ls1-vm1` |
| `host2` | `bash scripts/part2/setup-host2.sh` | Tạo `vm2` với IP `10.0.1.20/24` và gắn vào `ls1-vm2` |

Sau khi cả hai workload đã được tạo, chạy lệnh sau trên cả ba máy.

```bash
bash scripts/part2/verify.sh
```

- Trên `central`, kiểm tra hai cổng logic đã được gắn với chassis tương ứng và có trạng thái `up`.
- Trên `host1` và `host2`, kiểm tra IP trong namespace và kết quả ping giữa hai workload. Kết quả mong đợi là `0% packet loss` ở cả hai chiều.

## 4. Bắt và phân tích gói tin Geneve

Mở hai phiên SSH vào `host1`. Cài `tcpdump` nếu chưa có. Trong phiên thứ nhất, bắt lưu lượng Geneve trên giao diện Host-only. Dùng `ip -br addr` để xác định giao diện nếu máy dùng tên khác `enp0s8`.

```bash
sudo tcpdump -i enp0s8 -nn -w - 'udp port 6081' > ~/geneve.pcap
```

Trong phiên thứ hai, tạo lưu lượng ICMP từ `vm1` đến `vm2`.

```bash
sudo ip netns exec vm1 ping -c 10 10.0.1.20
```

Khi ping kết thúc, nhấn **Ctrl+C** ở phiên thứ nhất để dừng bắt gói, rồi tải tệp về bằng PowerShell trên Windows.

```powershell
scp sdn@192.168.56.11:/home/sdn/geneve.pcap .
```

Mở `geneve.pcap` bằng Wireshark và dùng bộ lọc hiển thị `geneve && icmp` để xem gói ICMP bên trong tunnel Geneve.

## 5. Khôi phục sau khi khởi động lại

### Môi trường Part 2

Network namespace mất sau khi máy ảo khởi động lại. Nếu môi trường đang ở Part 2, chạy lại lệnh thiết lập workload tương ứng trong bảng ở [mục 3](#3-part-2--tạo-logical-switch-và-kiểm-tra-geneve) trên máy vừa khởi động lại, rồi kiểm tra kết nối. Các script thiết lập xóa và tạo lại workload, vì vậy cấu hình bổ sung trong namespace sẽ mất khi chạy lại.

### Môi trường Part 3

Dùng các máy ảo đã có sẵn cơ sở dữ liệu OVN và cấu hình OVS của Part 3. Chạy lần lượt trên `central`, `host1` và `host2`.

```bash
sudo bash scripts/part3/restore_part3.sh
```

- Trên `central`, script kiểm tra cấu hình gateway và NAT của router `lr1`, kiểm tra ánh xạ `physnet1:br-ex` và gán lại IP `172.16.0.1/24` cho `br-ex`.
- Trên `host1` và `host2`, script tạo lại các namespace bị thiếu. `host1` khôi phục `vm1` và `vm3` (`10.0.2.10/24`), còn `host2` khôi phục `vm2`. Nếu namespace còn tồn tại nhưng thiếu liên kết OVS hoặc giao diện, script báo lỗi để kiểm tra thủ công.

Khi cả ba máy đã sẵn sàng, kiểm tra lại kết nối giữa `vm1` và `vm2` theo mục 3. Từ `host1`, kiểm tra thêm đường đi từ `vm1` sang `vm3` và đến IP trên `br-ex`.

```bash
sudo ip netns exec vm1 ping -c 3 10.0.2.10
sudo ip netns exec vm1 ping -c 3 172.16.0.1
```

### Môi trường Part 4 và Part 5

Sau khi bật các VM đã hoàn thành Part 4 hoặc Part 5, chạy **một** lệnh tương ứng từ `~/SDN-Project` trên mỗi máy theo thứ tự `central` → `host1` → `host2`.

| Mốc đã hoàn thành | Lệnh trên từng máy | Runtime được khôi phục |
| --- | --- | --- |
| Part 4 | `sudo bash scripts/part4/restore_part4.sh` | Runtime Part 3, HTTP/80 và listener TCP/2222 trong `vm3` |
| Part 5 | `sudo bash scripts/part5/restore_part5.sh` | Runtime Part 4, backend HTTP của `vm1` và `vm2`, namespace và DHCP của `vm4` |

Trên `central`, cả hai script kiểm tra ACL đã lưu trong OVN. Script Part 5 kiểm tra thêm DHCP Options và load balancer. Nếu mới có OVA Part 3, làm tiếp mục 6 và 7 để khai báo các cấu hình này. Trên các host, script kiểm tra dịch vụ hiện có trước khi khởi động. Script Part 5 dùng DHCP để cấp lại `10.0.2.20/24` cho `vm4` nếu cần.

Các HTTP server và listener do script khởi động chạy bằng unit systemd tạm, nên có thể đóng phiên SSH sau khi restore. Xem log của unit trên máy tương ứng nếu dịch vụ khởi động thất bại.

```bash
# host1
sudo journalctl -u sdn-lab-vm3-http.service -n 30 --no-pager
sudo journalctl -u sdn-lab-vm3-tcp2222.service -n 30 --no-pager
sudo journalctl -u sdn-lab-vm1-http.service -n 30 --no-pager

# host2
sudo journalctl -u sdn-lab-vm2-http.service -n 30 --no-pager
```

## 6. Part 4 — Firewall phân tán bằng ACL

Bắt đầu từ môi trường đã hoàn thành Part 3. Các lệnh bên dưới dùng `python3`, `curl` và `netcat-openbsd` trên hai host.

### Baseline trước ACL

Trên `host1`, chạy hai lệnh trong hai terminal riêng và giữ chúng mở.

```bash
# Terminal 1
sudo mkdir -p /tmp/web3
printf '%s\n' 'served by vm3' | sudo tee /tmp/web3/index.html
sudo ip netns exec vm3 python3 -m http.server 80 --directory /tmp/web3

# Terminal 2
sudo ip netns exec vm3 nc -lk 2222
```

Trên `host2`, xác nhận HTTP trả `200`, TCP/2222 kết nối được và ping có phản hồi.

```bash
sudo ip netns exec vm2 curl -sS -m 3 -o /dev/null -w '%{http_code}\n' http://10.0.2.10/
sudo ip netns exec vm2 nc -zv -w 3 10.0.2.10 2222
sudo ip netns exec vm2 ping -c 2 -W 1 10.0.2.10
```

### Port group và ACL trên central

```bash
sudo ovn-nbctl pg-add pg_web ls2-vm3
sudo ovn-nbctl --log --severity=warning --name=web-deny \
  acl-add pg_web to-lport 1000 'outport == @pg_web && ip4' drop
sudo ovn-nbctl acl-add pg_web to-lport 1001 \
  'outport == @pg_web && ip4 && tcp.dst == 80' allow-related
sudo ovn-nbctl acl-add pg_web to-lport 1001 \
  'outport == @pg_web && ip4 && icmp4 && ip4.src == 10.0.1.10' allow-related
sudo ovn-nbctl acl-list pg_web
```

### Checkpoint 4

Chạy lại ba lệnh baseline trên `host2`. Trên `host1`, chạy thêm hai phép thử ping và lấy log sau khi tạo lưu lượng bị chặn từ `vm2`.

```bash
sudo ip netns exec vm1 ping -c 2 -W 1 10.0.2.10
sudo ip netns exec vm3 ping -c 2 -W 1 10.0.1.20
sudo grep -F 'web-deny' /var/log/ovn/ovn-controller.log \
  | tail -n 5 | tee ~/checkpoint4-web-deny.txt
```

| Phép thử | Kết quả mong đợi |
| --- | --- |
| `vm2` → `vm3` HTTP/80 | HTTP `200` |
| `vm2` → `vm3` TCP/2222 | Timeout |
| `vm2` → `vm3` ICMP | `100% packet loss` |
| `vm1` → `vm3` ICMP | Có reply |
| `vm3` → `vm2` ICMP | Có reply nhờ conntrack cho phép gói phản hồi |

Lưu năm kết quả, ít nhất một dòng `web-deny` và rule `from-lport` bên dưới cho báo cáo. Nếu cần xem conntrack, chạy `sudo ovs-appctl dpctl/dump-conntrack | grep -F '10.0.2.10'` trên `host1` trong lúc có lưu lượng được phép đến `vm3`.

### Rule chặn tại nguồn

Trước khi thêm rule này, lưu log `web-deny` và [output trace ở mục 8](#8-ovn-trace--phân-tích-gói-tin-bị-chặn). Sau đó chạy trên `central`.

```bash
sudo ovn-nbctl acl-add ls1 from-lport 1100 \
  'inport == "ls1-vm2" && ip4.dst == 10.0.2.10 && tcp.dst == 2222' drop
sudo ovn-nbctl acl-list ls1
```

Thử lại TCP/2222 từ `vm2`. Lần này lưu lượng bị chặn ngay ở ingress của `ls1` trên `host2`.

## 7. Part 5 — DHCP và load balancer L4

### DHCP cho vm4

Trên `central`, tạo DHCP Options và gắn vào cổng của `vm4`.

```bash
dhcp_uuid=$(sudo ovn-nbctl create DHCP_Options cidr=10.0.2.0/24 \
  options='"lease_time"="3600" "router"="10.0.2.1" "server_id"="10.0.2.1" "server_mac"="00:00:00:00:ff:02"')
sudo ovn-nbctl lsp-add ls2 ls2-vm4
sudo ovn-nbctl lsp-set-addresses ls2-vm4 '00:00:00:00:02:20 10.0.2.20'
sudo ovn-nbctl lsp-set-port-security ls2-vm4 '00:00:00:00:02:20 10.0.2.20'
sudo ovn-nbctl lsp-set-dhcpv4-options ls2-vm4 "$dhcp_uuid"
sudo ovn-nbctl dhcp-options-list
```

Trên `host2`, cài `isc-dhcp-client` nếu chưa có `dhclient`. Chạy helper từ `~/SDN-Project` khi chưa tạo `vm4`.

```bash
bash scripts/part2/add-vm.sh vm4 ls2-vm4 00:00:00:00:02:20 dhcp
sudo ip netns exec vm4 dhclient -v vm4
sudo ip -n vm4 -br -4 addr show dev vm4
sudo ip -n vm4 -4 route show dev vm4
```

Mong đợi `DHCPACK` và `bound to 10.0.2.20` trong output `dhclient`, địa chỉ `10.0.2.20/24` và route mặc định qua `10.0.2.1`.

### Hai backend HTTP và VIP

Trên `host1`, tạo trang cho `vm1` và chạy HTTP server. Giữ terminal chạy server mở.

```bash
sudo mkdir -p /tmp/web1
printf '%s\n' 'served by vm1' | sudo tee /tmp/web1/index.html
sudo ip netns exec vm1 python3 -m http.server 80 --directory /tmp/web1
```

Trên `host2`, làm tương tự cho `vm2`. Dùng terminal khác để chạy các lệnh kiểm tra.

```bash
sudo mkdir -p /tmp/web2
printf '%s\n' 'served by vm2' | sudo tee /tmp/web2/index.html
sudo ip netns exec vm2 python3 -m http.server 80 --directory /tmp/web2
```

Trên `central`, tạo VIP và gắn load balancer vào switch của client.

```bash
sudo ovn-nbctl lb-add lb-web 10.0.100.100:80 '10.0.1.10:80,10.0.1.20:80' tcp
sudo ovn-nbctl ls-lb-add ls2 lb-web
sudo ovn-nbctl ls-lb-list ls2
```

### Checkpoint 5

Trên `host2`, gửi nhiều kết nối mới từ `vm4`, rồi xem conntrack ngay sau đó.

```bash
for i in $(seq 1 10); do
  sudo ip netns exec vm4 curl -fsS -m 3 http://10.0.100.100/
done | sort | uniq -c

sudo ovs-appctl dpctl/dump-conntrack | grep -F '10.0.100.100'
```

Lưu ba output cho báo cáo.

1. `dhclient` xác nhận `vm4` nhận IP `10.0.2.20`.
2. `uniq -c` hiển thị cả `served by vm1` và `served by vm2`. Số lượt mỗi backend có thể khác nhau.
3. Conntrack có VIP `10.0.100.100` và IP backend `10.0.1.10` hoặc `10.0.1.20`, thể hiện ánh xạ DNAT.

### Health check cho load balancer (tự chọn)

Sau khi kiểm thử dừng HTTP server trên `vm2` với health check chưa bật, chạy script trên `central`. Script dùng `10.0.1.254` làm IP nguồn của probe, nên địa chỉ này cần còn trống trên `ls1`.

```bash
bash scripts/part5/setup-lb-health-check.sh
sudo ovn-sbctl --columns=ip,status list Service_Monitor
```

Khi `10.0.1.10` hiện `online` và `10.0.1.20` hiện `offline`, chạy lại vòng `curl` của Checkpoint 5 trên `host2`. Mong đợi `10 served by vm1`.

## 8. OVN Trace — Phân tích gói tin bị chặn

Trên `central`, chạy trace sau khi áp dụng ACL `pg_web` và trước khi thêm rule `from-lport` ở `ls1`. Lưu output đầy đủ bằng `tee`.

```bash
sudo ovn-trace --detailed ls1 \
  'inport == "ls1-vm2" && eth.src == 00:00:00:00:01:20 &&
   eth.dst == 00:00:00:00:ff:01 && ip4.src == 10.0.1.20 &&
   ip4.dst == 10.0.2.10 && ip.ttl == 64 && tcp && tcp.dst == 2222' \
  | tee ~/ovn-trace-vm2-vm3-2222.txt
```

Trong báo cáo, đặt chú thích dưới từng khối ingress và egress của output. `ls1` chọn cổng dẫn đến `lr1` dựa vào MAC gateway. `lr1` định tuyến sang `ls2`, giảm TTL từ `64` xuống `63` và phân giải MAC của `vm3`. Sau khi `ls2` chọn `ls2-vm3`, `ls_out_acl_eval` ghi verdict `web-deny` và `ls_out_acl_action` thực thi quyết định drop.

Lệnh trên mô phỏng trạng thái conntrack mặc định `est|trk` như trong output của nhóm. Dòng `LOG:` trong trace là quyết định mô phỏng. Log `web-deny` trong `ovn-controller.log` trên `host1` là bằng chứng của phép thử thật.
