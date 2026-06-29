-- =====================================================
-- VERSÃO SUPER SIMPLES - Criar tabela temporária primeiro
-- =====================================================

-- Tabela temporária com todos os produtos
CREATE TEMP TABLE temp_todos_produtos (
    Brand VARCHAR(100),
    Description VARCHAR(100),
    Size VARCHAR(20)
);

-- Inserir de cada tabela SEM fazer joins
INSERT INTO temp_todos_produtos SELECT DISTINCT Brand, Description, Size FROM PricingPurchasesDec;
INSERT INTO temp_todos_produtos SELECT DISTINCT Brand, Description, Size FROM SalesDec;
INSERT INTO temp_todos_produtos SELECT DISTINCT Brand, Description, Size FROM PurchasesDec;
INSERT INTO temp_todos_produtos SELECT DISTINCT Brand, Description, Size FROM BegInvDec;
INSERT INTO temp_todos_produtos SELECT DISTINCT Brand, Description, Size FROM EndInvDec;

-- Agora criar dimProduto apenas com os únicos
CREATE TABLE dimProduto (
    ProdutoID INTEGER PRIMARY KEY AUTOINCREMENT,
    Marca VARCHAR(100),
    Descricao VARCHAR(100),
    Tamanho VARCHAR(20),
    Volume INT,
    Preco FLOAT
);

INSERT INTO dimProduto (Marca, Descricao, Tamanho, Volume, Preco)
SELECT DISTINCT 
    t.Brand,
    t.Description,
    t.Size,
    p.Volume,
    p.Price
FROM temp_todos_produtos t
LEFT JOIN PricingPurchasesDec p 
    ON t.Brand = p.Brand 
    AND t.Description = p.Description 
    AND t.Size = p.Size;

-- Criar índice
CREATE INDEX idx_produto_lookup ON dimProduto(Marca, Descricao, Tamanho);

-- Limpar temporária
DROP TABLE temp_todos_produtos;

-- =====================================================
-- Resto igual
-- =====================================================

CREATE TABLE dimLoja (
    LojaID INTEGER PRIMARY KEY AUTOINCREMENT,
    Loja INT,
    Cidade VARCHAR(50)
);

INSERT INTO dimLoja (Loja, Cidade)
SELECT DISTINCT Store, City FROM BegInvDec
UNION
SELECT DISTINCT Store, City FROM EndInvDec;

CREATE INDEX idx_loja_lookup ON dimLoja(Loja);


CREATE TABLE dimFornecedor (
    FornecedorID INTEGER PRIMARY KEY AUTOINCREMENT,
    NumeroFornecedor INT,
    NomeFornecedor VARCHAR(100)
);

INSERT INTO dimFornecedor (NumeroFornecedor, NomeFornecedor)
SELECT DISTINCT VendorNumber, VendorName FROM PurchasesDec;

CREATE INDEX idx_fornecedor_lookup ON dimFornecedor(NumeroFornecedor);


CREATE TABLE Calendario (
    CalendarioID INTEGER PRIMARY KEY AUTOINCREMENT,
    Data DATE,
    Dia INT,
    Mes INT,
    Ano INT
);

WITH RECURSIVE datas(data) AS (
    SELECT DATE('2016-01-01')
    UNION ALL
    SELECT DATE(data, '+1 day')
    FROM datas
    WHERE data < '2017-12-31'
)
INSERT INTO Calendario (Data, Dia, Mes, Ano)
SELECT 
    data,
    CAST(strftime('%d', data) AS INT),
    CAST(strftime('%m', data) AS INT),
    CAST(strftime('%Y', data) AS INT)
FROM datas;

CREATE INDEX idx_calendario_lookup ON Calendario(Data);


CREATE TABLE Vendas (
    CalendarioID INT,
    LojaID INT,
    Contador INT,
    ValorVendaTotal FLOAT
);

INSERT INTO Vendas (CalendarioID, LojaID, Contador, ValorVendaTotal)
SELECT 
    c.CalendarioID,
    l.LojaID,
    COUNT(*) AS Contador,
    SUM(s.SalesDollars) AS ValorVendaTotal
FROM SalesDec s
JOIN dimLoja l ON s.Store = l.Loja
JOIN Calendario c ON DATE(s.SalesDate) = c.Data
GROUP BY c.CalendarioID, l.LojaID;


CREATE TABLE DetalheVendas (
    CalendarioID INT,
    ProdutoID INT,
    LojaID INT,
    Quantidade INT,
    PrecoIndividual FLOAT,
    ValorVenda FLOAT
);

INSERT INTO DetalheVendas (CalendarioID, ProdutoID, LojaID, Quantidade, PrecoIndividual, ValorVenda)
SELECT 
    c.CalendarioID,
    p.ProdutoID,
    l.LojaID,
    s.SalesQuantity,
    s.SalesDollars / NULLIF(s.SalesQuantity, 0),
    s.SalesDollars
FROM SalesDec s
JOIN dimProduto p ON s.Brand = p.Marca AND s.Description = p.Descricao AND s.Size = p.Tamanho
JOIN dimLoja l ON s.Store = l.Loja
JOIN Calendario c ON DATE(s.SalesDate) = c.Data;


CREATE TABLE Compras (
    CalendarioID INT,
    ProdutoID INT,
    FornecedorID INT,
    NumeroFatura INT
);

INSERT INTO Compras (CalendarioID, ProdutoID, FornecedorID, NumeroFatura)
SELECT DISTINCT
    c.CalendarioID,
    p.ProdutoID,
    f.FornecedorID,
    pu.PONumber
FROM PurchasesDec pu
JOIN dimProduto p ON pu.Brand = p.Marca AND pu.Description = p.Descricao AND pu.Size = p.Tamanho
JOIN dimFornecedor f ON pu.VendorNumber = f.NumeroFornecedor
JOIN Calendario c ON DATE(pu.PODate) = c.Data;


CREATE TABLE DetalheCompras (
    CalendarioID INT,
    ProdutoID INT,
    FornecedorID INT,
    PrecoIndividual FLOAT,
    Quantidade INT
);

INSERT INTO DetalheCompras (CalendarioID, ProdutoID, FornecedorID, PrecoIndividual, Quantidade)
SELECT 
    c.CalendarioID,
    p.ProdutoID,
    f.FornecedorID,
    pu.Dollars / NULLIF(pu.Quantity, 0),
    pu.Quantity
FROM PurchasesDec pu
JOIN dimProduto p ON pu.Brand = p.Marca AND pu.Description = p.Descricao AND pu.Size = p.Tamanho
JOIN dimFornecedor f ON pu.VendorNumber = f.NumeroFornecedor
JOIN Calendario c ON DATE(pu.PODate) = c.Data;


CREATE TABLE Inventario (
    CalendarioID INT,
    ProdutoID INT,
    LojaID INT,
    Quantidade INT,
    TipoInventario VARCHAR(10)  -- 'Inicial' ou 'Final'
);

INSERT INTO Inventario (CalendarioID, ProdutoID, LojaID, Quantidade, TipoInventario)
SELECT 
    c.CalendarioID,
    p.ProdutoID,
    l.LojaID,
    b.onHand,
    'Inicial'
FROM BegInvDec b
JOIN dimProduto p ON b.Brand = p.Marca AND b.Description = p.Descricao AND b.Size = p.Tamanho
JOIN dimLoja l ON b.Store = l.Loja
JOIN Calendario c ON DATE(b.startDate) = c.Data;

-- Inserir Ending Inventory
INSERT INTO Inventario (CalendarioID, ProdutoID, LojaID, Quantidade, TipoInventario)
SELECT 
    c.CalendarioID,
    p.ProdutoID,
    l.LojaID,
    e.onHand,
    'Final'
FROM EndInvDec e
JOIN dimProduto p ON e.Brand = p.Marca AND e.Description = p.Descricao AND e.Size = p.Tamanho
JOIN dimLoja l ON e.Store = l.Loja
JOIN Calendario c ON DATE(e.endDate) = c.Data;


SELECT COUNT(*)  FROM dimProduto;

SELECT COUNT(*) AS dimLoja FROM dimLoja;

SELECT COUNT(*) AS dimFornecedor FROM dimFornecedor;

SELECT COUNT(*) AS Calendario FROM Calendario;

SELECT COUNT(*) AS Vendas FROM Vendas;

SELECT COUNT(*) AS DetalheVendas FROM DetalheVendas;

SELECT COUNT(*) AS Compras FROM Compras;

SELECT COUNT(*) AS DetalheCompras FROM DetalheCompras;

SELECT COUNT(*) AS Inventario FROM Inventario;


SELECT * FROM dimProduto LIMIT 10;

SELECT * FROM dimLoja LIMIT 10;

SELECT * FROM dimFornecedor LIMIT 10;

SELECT * FROM Calendario LIMIT 10;

SELECT * FROM Vendas LIMIT 10;

SELECT * FROM DetalheVendas LIMIT 10;

SELECT * FROM Compras LIMIT 10;

SELECT * FROM DetalheCompras LIMIT 10;

SELECT * FROM Inventario LIMIT 10;



-- =====================================================
-- VERIFICAR DUPLICADOS EM CADA TABELA
-- =====================================================

-- dimProduto - verificar se há duplicados de Marca+Descricao+Tamanho
SELECT 
    Marca, 
    Descricao, 
    Tamanho, 
    COUNT(*) as Duplicados
FROM dimProduto
GROUP BY Marca, Descricao, Tamanho
HAVING COUNT(*) > 1;

-- dimLoja - verificar duplicados de Loja
SELECT 
    Loja, 
    COUNT(*) as Duplicados
FROM dimLoja
GROUP BY Loja
HAVING COUNT(*) > 1;

-- dimFornecedor - verificar duplicados de NumeroFornecedor
SELECT 
    NumeroFornecedor, 
    COUNT(*) as Duplicados
FROM dimFornecedor
GROUP BY NumeroFornecedor
HAVING COUNT(*) > 1;

-- Vendas - verificar duplicados de CalendarioID+LojaID
SELECT 
    CalendarioID, 
    LojaID, 
    COUNT(*) as Duplicados
FROM Vendas
GROUP BY CalendarioID, LojaID
HAVING COUNT(*) > 1;

-- DetalheVendas - verificar linhas completamente duplicadas
SELECT 
    CalendarioID, 
    ProdutoID, 
    LojaID, 
    Quantidade, 
    PrecoIndividual, 
    ValorVenda,
    COUNT(*) as Duplicados
FROM DetalheVendas
GROUP BY CalendarioID, ProdutoID, LojaID, Quantidade, PrecoIndividual, ValorVenda
HAVING COUNT(*) > 1
LIMIT 10;

-- Compras - verificar duplicados
SELECT 
    CalendarioID, 
    ProdutoID, 
    FornecedorID, 
    NumeroFatura,
    COUNT(*) as Duplicados
FROM Compras
GROUP BY CalendarioID, ProdutoID, FornecedorID, NumeroFatura
HAVING COUNT(*) > 1
LIMIT 10;

-- DetalheCompras - verificar duplicados
SELECT 
    CalendarioID, 
    ProdutoID, 
    FornecedorID, 
    PrecoIndividual, 
    Quantidade,
    COUNT(*) as Duplicados
FROM DetalheCompras
GROUP BY CalendarioID, ProdutoID, FornecedorID, PrecoIndividual, Quantidade
HAVING COUNT(*) > 1
LIMIT 10;

-- Inventario - verificar duplicados
SELECT 
    CalendarioID, 
    ProdutoID, 
    LojaID, 
    Quantidade,
    COUNT(*) as Duplicados
FROM Inventario
GROUP BY CalendarioID, ProdutoID, LojaID, Quantidade
HAVING COUNT(*) > 1
LIMIT 10;



