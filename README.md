# OVN SDN Lab

Bài lab triển khai Open Virtual Network (OVN) và Open vSwitch (OVS) trên ba máy ảo Ubuntu. Part 1 đăng ký các chassis với OVN. Part 2 tạo logical switch và kiểm tra lưu lượng giữa các workload qua tunnel Geneve. Repository cũng có script khôi phục môi trường Part 3 sau khi import hoặc khởi động lại máy ảo.

## 1. Chuẩn bị môi trường

1. Cài VirtualBox và import các máy ảo Ubuntu từ bộ OVA Part 1 được cung cấp qua Google Drive. Sử dụng tài khoản `sdn` có quyền `sudo`.
2. Tạo mạng Host-only với địa chỉ `192.168.56.1/24` và tắt DHCP của VirtualBox trên mạng này.
3. Trên mỗi máy ảo, đặt **Adapter 1** ở chế độ NAT và **Adapter 2** nối vào cùng mạng Host-only. Khởi động cả ba máy và kiểm tra hostname cùng IP Host-only theo bảng sau.

| Hostname | IP Host-only | Vai trò |
| --- | --- | --- |
| `central` | `192.168.56.10` | Chạy OVN Northbound và Southbound |
| `host1` | `192.168.56.11` | Chạy workload `vm1` |
| `host2` | `192.168.56.12` | Chạy workload `vm2` |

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
