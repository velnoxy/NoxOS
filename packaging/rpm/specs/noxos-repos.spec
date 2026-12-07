# NoxOS paket deposu yapılandırması ve imzalama anahtarı.
# Kaynaklar depodaki dosyalardan gelir: configs/etc/yum.repos.d/noxos.repo,
# configs/etc/pki/rpm-gpg/RPM-GPG-KEY-noxos (publish-repo.yml SOURCES'a kopyalar).
Name:           noxos-repos
Version:        1
Release:        1
Summary:        NoxOS package repository configuration and signing key
License:        MIT
URL:            https://depo.velnoxy.lol/
BuildArch:      noarch
Source0:        noxos.repo
Source1:        RPM-GPG-KEY-noxos

%description
Repository definitions for depo.velnoxy.lol and the NoxOS package signing
public key used by dnf5 to verify packages and repository metadata.

%prep

%build

%install
install -Dm0644 %{SOURCE0} %{buildroot}%{_sysconfdir}/yum.repos.d/noxos.repo
install -Dm0644 %{SOURCE1} %{buildroot}%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-noxos

%files
%config(noreplace) %{_sysconfdir}/yum.repos.d/noxos.repo
%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-noxos

%changelog
* Mon Dec 07 2026 NoxOS <depo@velnoxy.lol> - 1-1
- İlk sürüm: depo.velnoxy.lol depoları ve imzalama anahtarı.
