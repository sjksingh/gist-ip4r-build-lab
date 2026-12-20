SELECT opc.opcname, p.amprocnum, p.amproc
FROM pg_index i
JOIN pg_opclass opc ON opc.oid = i.indclass[0]
JOIN pg_amproc p ON p.amprocfamily = opc.opcfamily
WHERE i.indexrelid = 'your_index'::regclass
ORDER BY p.amprocnum;
-- GiST only: amprocnum 11 = sortsupport. No row 11: no sorted build.
