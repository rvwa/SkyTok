// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#pragma once
#include "archo.h"

class ZMachO
{
public:
	ZMachO();
	~ZMachO();

public:
	// bReadOnly (SkyTok 1.4.17): map the file read-only; only for a binary nothing is injected into.
	bool Init(const char* szFile, bool bReadOnly = false);
	bool InitV(const char* szPath, ...);
	bool Free();
	void PrintInfo();
	bool CheckSignature() const;
	bool Sign(ZSignAsset* pSignAsset,
				bool bForce, 
				string strBundleId, 
				string strInfoSHA1, 
				string strInfoSHA256, 
				const string& strCodeResourcesData);
	bool InjectDylib(bool bWeakInject, const char* szDylibFile);
	void RemoveDylibs(const set<string>& setDylibs);

private:
	bool OpenFile(const char* szPath, bool bReadOnly = false);
	bool RemapWritable();
	bool CloseFile();

	bool NewArchO(uint8_t* pBase, uint32_t uLength, uint32_t uFileOffset);
	void FreeArchOes();
	bool ReallocCodeSignSpace();

private:
	size_t			m_sSize;
	string			m_strFile;
	uint8_t*		m_pBase;
	bool			m_bCSRealloced;
	bool			m_bReadOnly;
	vector<ZArchO*> m_arrArchOes;
};
