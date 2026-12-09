fio = input('fio', 's');
offset = input('sdvig');
sigma = input('sigma');

codes = double(fio);
w = length(dec2bin(max([codes 0]), 8));
dataBits = zeros(1, length(codes) * w);

for i = 1:length(codes)
    j = (i - 1) * w + 1;
    dataBits(j:j + w - 1) = dec2bin(codes(i), w) - '0';
end

L = length(dataBits);

disp('Получившаяся последовательность бит:');
disp(dataBits);

figure;
stem(dataBits);
grid on;
title('Биты введённого текста');
xlabel('Номер бита');
ylabel('Значение');


poly = [1 1 0 0 0 1 1 0];
M = length(poly) - 1;

crc = calculateCRC(dataBits, poly);
msg = [dataBits crc];


gold1 = generateGold();
G = length(gold1);
pad = mod(-length(msg), 4);
code = hamming([msg zeros(1, pad)]);
frameBits = [gold1 code];


figure;
display('gold+(data+crc)hem');
display(frameBits);
stem(frameBits);
grid on;
title('Последовательность Голда, данные и CRC');
xlabel('Номер бита');
ylabel('Значение');


N = 10;
txWave = repelem(frameBits, N);
numSamples = length(txWave);

figure;
plot(txWave);
grid on;
title('Сигнал до добавления шума');
xlabel('Номер отсчёта');
ylabel('Амплитуда');


Signal = zeros(1, 2 * numSamples);
Signal(offset + 1 : offset + numSamples) = txWave;

figure;
stem(Signal);
grid on;
title('Сигнал в массиве с нулями');
xlabel('Номер отсчёта');
ylabel('Амплитуда');


fs = 1000;

noise = sigma * randn(size(Signal));
receivedSignal = Signal + noise;

figure;
plot(receivedSignal);
grid on;
title('Принятый сигнал с шумом');
xlabel('Номер отсчёта');
ylabel('Амплитуда');


startSample = correlationReceiver(receivedSignal, gold1, N, numSamples);

disp('Начало синхросигнала:');
disp(startSample);


receivedFrame = receivedSignal(startSample : startSample + numSamples - 1);
receivedBits = decideBits(receivedFrame, N);


msgRx = dhamming(receivedBits(G + 1 : end));
dataRx = msgRx(1:L);
crcRx = msgRx(L + 1 : L + M);
crcOK = checkCRC(dataRx, crcRx, poly);

if crcOK
    disp('Ошибок не обнаружено');
    
else
    disp('Обнаружена ошибка');
   
end
textRx = blanks(length(fio));
for i = 1:length(fio)
    j = (i - 1) * w + 1;
    textRx(i) = char(bin2dec(char(dataRx(j:j + w - 1) + '0')));
end
disp('Полученный текст:');
disp(textRx);


Nvalues = [N/2 N 2*N];

figure;
subplot(2, 1, 1);
hold on;
grid on;
title('Спектр передаваемого сигнала');
xlabel('Частота, Гц');
ylabel('Амплитуда');

subplot(2, 1, 2);
hold on;
grid on;
title('Спектр принятого сигнала с шумом');
xlabel('Частота, Гц');
ylabel('Амплитуда');

for k = 1:3
    currentN = Nvalues(k);

    if currentN == N
        tx = Signal;
        rx = receivedSignal;
    else
        signal = repelem(frameBits, currentN);
        shift = round(offset * currentN / N);
        tx = zeros(1, 2 * length(signal));
        tx(shift + 1 : shift + length(signal)) = signal;
        rx = tx + sigma * randn(size(tx));
    end

    Y = abs(fft(tx)) / length(tx);
    noisyY = abs(fft(rx)) / length(rx);
    frequency = (0:length(Y)-1) * fs / length(Y);
    half = 1:(floor(length(Y)/2) + 1);

    subplot(2, 1, 1);
    plot(frequency(half), Y(half));

    subplot(2, 1, 2);
    plot(frequency(half), noisyY(half));
end

subplot(2, 1, 1);
hold off;
legend('N/2', 'N бит', 'N*2');

subplot(2, 1, 2);
hold off;
legend('N/2', 'N бит', 'N*2');



N0 = 14;
wave0 = repelem([gold1 msg], N0);
len0 = length(wave0);
maxOffset = length(Signal) - numSamples;
sig0 = zeros(1, maxOffset + len0);
sig0(offset + (1:len0)) = wave0;

channelSignals = {sig0, Signal};
frameLengths = [len0, numSamples];
samplesPerBit = [N0, N];
maxSignalLength = max(length(sig0), length(Signal));

sigmas = 0 : 0.2 : 5;
nRep = 200;
nBlk = ceil(L / 4);

ber0 = zeros(size(sigmas));
ber1 = zeros(size(sigmas));
bler0 = zeros(size(sigmas));
bler1 = zeros(size(sigmas));

for k = 1:length(sigmas)
    bitErr = [0 0];
    blkErr = [0 0];

    for r = 1:nRep
        noise = sigmas(k) * randn(1, maxSignalLength);

        for v = 1:2
            tx = channelSignals{v};
            rx = tx + noise(1:length(tx));
            len = frameLengths(v);
            currentN = samplesPerBit(v);

            first = correlationReceiver(rx, gold1, currentN, len);
            bits = decideBits(rx(first:first + len - 1), currentN);
            info = bits(G + 1 : end);

            if v == 2
                info = dhamming(info);
            end

            err = info(1:L) ~= dataBits;
            bitErr(v) = bitErr(v) + nnz(err);

            for i = 1:4:L
                last = min(i + 3, L);
                if any(err(i:last))
                    blkErr(v) = blkErr(v) + 1;
                end
            end
        end
    end

    ber0(k) = bitErr(1) / (L * nRep);
    ber1(k) = bitErr(2) / (L * nRep);
    bler0(k) = blkErr(1) / (nBlk * nRep);
    bler1(k) = blkErr(2) / (nBlk * nRep);
end

comparisonLabels = {sprintf('Без Хэмминга'), ...
                    sprintf('Хэмминг')};

figure;
plot(sigmas, ber0, '-o', sigmas, ber1, '-s');
grid on;
xlabel('Шум \sigma');
ylabel('BER');
title('Доля ошибочных битов ФИО');
legend(comparisonLabels, 'Location', 'best');

figure;
plot(sigmas, bler0, '-o', sigmas, bler1, '-s');
grid on;
xlabel('Шум \sigma');
ylabel('BLER');
title('Доля ошибочных блоков ФИО');
legend(comparisonLabels, 'Location', 'best');




function crcBits = calculateCRC(dataBits, poly)
    M = length(poly) - 1;
    crcWork = [dataBits zeros(1, M)];

    for i = 1:length(dataBits)
        if crcWork(i) == 1
            for j = 1:length(poly)
                crcWork(i + j - 1) = xor(crcWork(i + j - 1), poly(j));
            end
        end
    end

    crcBits = crcWork(end-M+1:end);
end

function gold1 = generateGold()
    G = 31;
    x1 = [1 0 0 0 1];
    y1 = [1 1 0 0 0];

    gold1 = zeros(1, G);

    for i = 1:G
        gold1(i) = xor(x1(5), y1(5));

        nx1 = xor(x1(4), x1(5));
        ny1 = xor(y1(2), y1(5));

        x1 = [nx1 x1(1:4)];
        y1 = [ny1 y1(1:4)];
    end
end

function startSample = correlationReceiver(receivedSignal, gold1, N, numSamples)
    a = 2 * gold1 - 1;
    goldWave = repelem(a, N);
    [cor, lag] = xcorr(receivedSignal, goldWave);

    idx = lag >= 0 & lag <= length(receivedSignal) - numSamples;
    cor = cor(idx);
    lag = lag(idx);

    [~, i] = max(cor);
    startSample = lag(i) + 1;
end

function bits = decideBits(rx, N)
    bits = zeros(1, length(rx) / N);

    for i = 1:length(bits)
        j = (i - 1) * N + 1;
        bits(i) = mean(rx(j:j + N - 1)) > 0.5;
    end
end

function crcOK = checkCRC(receivedData, receivedCRC, poly)
    M = length(poly) - 1;
    checkWork = [receivedData receivedCRC];

    for i = 1:length(receivedData)
        if checkWork(i) == 1
            for j = 1:length(poly)
                checkWork(i + j - 1) = xor(checkWork(i + j - 1), poly(j));
            end
        end
    end

    crcOK = all(checkWork(end-M+1:end) == 0);
end



function code = hamming(bits)
    code = zeros(1, length(bits) / 4 * 7);
    j = 1;

    for i = 1:4:length(bits)
        b = bits(i:i + 3);
        p1 = mod(b(1) + b(2) + b(4), 2);
        p2 = mod(b(1) + b(3) + b(4), 2);
        p4 = mod(b(2) + b(3) + b(4), 2);

        code(j:j + 6) = [p1 p2 b(1) p4 b(2) b(3) b(4)];
        j = j + 7;
    end
end


function bits = dhamming(code)
    bits = zeros(1, length(code) / 7 * 4);
    j = 1;

    for i = 1:7:length(code)
        b = code(i:i + 6);

        s1 = mod(sum(b([1 3 5 7])), 2);
        s2 = mod(sum(b([2 3 6 7])), 2);
        s4 = mod(sum(b([4 5 6 7])), 2);

        pos = s1 + 2*s2 + 4*s4;
        if pos > 0
            b(pos) = 1 - b(pos);
        end

        bits(j:j + 3) = b([3 5 6 7]);
        j = j + 4;
    end
end
