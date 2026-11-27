-- =====================================================================
-- Oficina Mecânica - dados de exemplo (PostgreSQL)
-- Roda depois do 01_ddl.sql, em banco vazio. O TRUNCATE ... RESTART IDENTITY torna o script
-- repetível e garante que os ids sejam 1, 2, 3... (os itens abaixo referenciam OS, serviços e peças por esses ids).
-- Datas relativas a CURRENT_DATE: as consultas dão o mesmo resultado em qualquer dia.
-- Este arquivo carrega ANTES das procedures e do trigger: o saldo de peca.estoque_atual já é o saldo
-- depois das OS abaixo, e o trigger de estoque não dispara sobre a carga.
-- =====================================================================
TRUNCATE item_peca, item_servico, ordem_servico, peca, servico, mecanico, veiculo, cliente RESTART IDENTITY CASCADE;

INSERT INTO cliente (cpf, nome, telefone, email) VALUES
 ('11122233344','Carlos Eduardo Menezes','(51) 99211-4410','carlos.menezes@email.com'),
 ('22233344455','Fernanda Lopes','(51) 98877-1203','fernanda.lopes@email.com'),
 ('33344455566','Ricardo Almeida','(51) 99345-7788','ricardo.almeida@email.com'),
 ('44455566677','Juliana Prado','(51) 99120-3321','juliana.prado@email.com'),
 ('55566677788','Marcos Vinícius Teixeira','(51) 98456-9090','marcos.teixeira@email.com'),
 ('66677788899','Patrícia Gomes','(51) 99765-0012','patricia.gomes@email.com'),
 ('77788899900','Anderson Rocha','(51) 98123-6655','anderson.rocha@email.com'),
 ('88899900011','Luciana Barros','(51) 99634-2780','luciana.barros@email.com');

INSERT INTO veiculo (id_cliente, placa, marca, modelo, ano, km_atual) VALUES
 ((SELECT id_cliente FROM cliente WHERE cpf = '11122233344'),'ABC1D23','Fiat','Argo',2020,45200),
 ((SELECT id_cliente FROM cliente WHERE cpf = '11122233344'),'DEF4567','Volkswagen','Gol',2014,118000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '22233344455'),'GHI2J34','Chevrolet','Onix',2021,38000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '33344455566'),'JKL8901','Ford','Ka',2016,92000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '44455566677'),'MNO3P45','Toyota','Corolla',2019,67000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '55566677788'),'PQR6789','Honda','Civic',2012,150000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '55566677788'),'STU5V67','Hyundai','HB20',2022,21000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '66677788899'),'VWX1234','Renault','Sandero',2015,104000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '77788899900'),'YZA7B89','Jeep','Renegade',2018,79000),
 ((SELECT id_cliente FROM cliente WHERE cpf = '88899900011'),'BCD2E34','Fiat','Uno',2011,163000);

INSERT INTO mecanico (cpf, nome, especialidade, ativo) VALUES
 ('12345678901','Roberto Silva','Motor e injeção',TRUE),
 ('23456789012','Tiago Fernandes','Suspensão e freios',TRUE),
 ('34567890123','Sérgio Lima','Elétrica e diagnóstico',TRUE),
 ('45678901234','Paulo Henrique','Geral',FALSE);

-- garantia_dias não é informado: vale o padrão de 90 dias (RN-01)
INSERT INTO servico (nome, valor_mao_obra) VALUES
 ('Troca de óleo e filtro',120.00),
 ('Alinhamento e balanceamento',150.00),
 ('Troca de pastilhas de freio',180.00),
 ('Troca de correia dentada',450.00),
 ('Revisão completa',380.00),
 ('Troca de bateria',60.00),
 ('Diagnóstico eletrônico',140.00),
 ('Troca de amortecedores',320.00);

INSERT INTO peca (codigo, descricao, preco_venda, estoque_atual, estoque_minimo) VALUES
 ('OL-5W30','Óleo 5W30 (1 L)',38.00,30,10),
 ('FL-OL01','Filtro de óleo',29.90,25,8),
 ('FL-AR01','Filtro de ar',42.00,12,6),
 ('PA-DIA01','Pastilha de freio dianteira (jogo)',135.00,6,5),
 ('CD-KIT01','Kit correia dentada',320.00,3,4),
 ('BT-60AH','Bateria 60 Ah',489.00,5,3),
 ('AM-DIA01','Amortecedor dianteiro (unidade)',210.00,2,4),
 ('VL-SPK01','Vela de ignição',24.50,40,12),
 ('DS-FRE01','Disco de freio (par)',260.00,4,3),
 ('LP-H4','Lâmpada H4',22.00,18,6),
 ('FL-FRE01','Fluido de freio DOT4 (500 ml)',28.00,9,6),
 ('AD-RAD01','Aditivo de radiador (1 L)',31.00,7,5);

-- Ordens de serviço (ids 1 a 17): 12 concluídas (C), 3 em execução (E), 1 aberta (A) e 1 cancelada (X)
INSERT INTO ordem_servico (id_veiculo, id_mecanico, data_abertura, data_conclusao, km_entrada, status) VALUES
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'PQR6789'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 120,CURRENT_DATE - 118,142000,'C'),  -- OS 1
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'PQR6789'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 95,CURRENT_DATE - 94,144500,'C'),  -- OS 2
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'STU5V67'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 70,CURRENT_DATE - 69,18000,'C'),  -- OS 3
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'PQR6789'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 45,CURRENT_DATE - 43,147800,'C'),  -- OS 4
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'STU5V67'),(SELECT id_mecanico FROM mecanico WHERE cpf = '34567890123'),CURRENT_DATE - 30,CURRENT_DATE - 29,20500,'C'),  -- OS 5
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'ABC1D23'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 100,CURRENT_DATE - 99,42000,'C'),  -- OS 6
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'ABC1D23'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 40,CURRENT_DATE - 38,44800,'C'),  -- OS 7
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'GHI2J34'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 60,CURRENT_DATE - 58,35000,'C'),  -- OS 8
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'JKL8901'),(SELECT id_mecanico FROM mecanico WHERE cpf = '45678901234'),CURRENT_DATE - 150,CURRENT_DATE - 147,88000,'C'),  -- OS 9
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'MNO3P45'),(SELECT id_mecanico FROM mecanico WHERE cpf = '34567890123'),CURRENT_DATE - 25,CURRENT_DATE - 24,66000,'C'),  -- OS 10
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'YZA7B89'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 20,CURRENT_DATE - 18,78500,'C'),  -- OS 11
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'DEF4567'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 12,CURRENT_DATE - 10,117500,'C'),  -- OS 12
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'VWX1234'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 3,NULL,103800,'E'),  -- OS 13
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'BCD2E34'),(SELECT id_mecanico FROM mecanico WHERE cpf = '12345678901'),CURRENT_DATE - 2,NULL,162500,'E'),  -- OS 14
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'JKL8901'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 1,NULL,91800,'E'),  -- OS 15
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'DEF4567'),(SELECT id_mecanico FROM mecanico WHERE cpf = '34567890123'),CURRENT_DATE - 0,NULL,118000,'A'),  -- OS 16
 ((SELECT id_veiculo FROM veiculo WHERE placa = 'YZA7B89'),(SELECT id_mecanico FROM mecanico WHERE cpf = '23456789012'),CURRENT_DATE - 15,NULL,79000,'X');  -- OS 17

-- Serviços executados. A OS 7 é um retorno em garantia (RN-01): mesmo serviço da OS 6, 59 dias depois, cobrado a 0,00
INSERT INTO item_servico (id_os, id_servico, valor_cobrado) VALUES
 (1,5,380.00),
 (1,1,120.00),
 (2,3,180.00),
 (2,2,150.00),
 (3,1,120.00),
 (4,4,450.00),
 (5,6,60.00),
 (6,3,180.00),
 (7,3,0.00),
 (8,8,320.00),
 (8,2,150.00),
 (9,5,380.00),
 (10,1,120.00),
 (10,7,140.00),
 (11,3,180.00),
 (11,2,150.00),
 (12,7,140.00),
 (13,4,450.00),
 (14,8,320.00),
 (15,7,140.00),
 (17,3,180.00);

-- Peças usadas (o preço unitário é o praticado na época; a OS 1 usou o óleo por 36,00, preço antigo)
INSERT INTO item_peca (id_os, id_peca, quantidade, preco_unitario) VALUES
 (1,1,4,36.00),
 (1,2,1,29.90),
 (1,3,1,42.00),
 (2,4,1,135.00),
 (2,11,1,28.00),
 (3,1,4,38.00),
 (3,2,1,29.90),
 (4,5,1,320.00),
 (4,12,1,31.00),
 (5,6,1,489.00),
 (6,4,1,135.00),
 (6,9,1,260.00),
 (8,7,2,210.00),
 (9,1,4,38.00),
 (9,2,1,29.90),
 (9,3,1,42.00),
 (9,8,4,24.50),
 (10,1,4,38.00),
 (10,2,1,29.90),
 (11,4,1,135.00),
 (13,5,1,320.00),
 (14,7,2,210.00);

-- Garantia: data de conclusão + garantia_dias do serviço (nas OS concluídas)
UPDATE item_servico i
   SET garantia_ate = os.data_conclusao + s.garantia_dias
  FROM ordem_servico os, servico s
 WHERE os.id_os = i.id_os AND s.id_servico = i.id_servico AND os.status = 'C';

-- Valor total = serviços + peças (OS cancelada fica com 0,00)
UPDATE ordem_servico o
   SET valor_total = COALESCE((SELECT SUM(valor_cobrado) FROM item_servico WHERE id_os = o.id_os), 0)
                   + COALESCE((SELECT SUM(quantidade * preco_unitario) FROM item_peca WHERE id_os = o.id_os), 0)
 WHERE o.status <> 'X';
