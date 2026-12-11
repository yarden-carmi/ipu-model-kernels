{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 != 'sigmoid' and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.channel_ds }} ;;
channel:
    SET LR15 {{ cr.pitch }} ; SET LR2 LR14 ;;
tile:
    SET LR8 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    SET LR5 LR11 ;;
    DEC LR5 1 ;;
{% if chunks <= 4 %}
{% for c in range(chunks) %}
    SET {{ ['LR0', 'LR3', 'LR6', 'LR1'][c] }} CR0 ;;
{% if c %}    INC {{ ['LR0', 'LR3', 'LR6', 'LR1'][c] }} {{ c * 128 if c == 1 else 255 }} ;;
{% if c == 2 %}    INC LR6 1 ;;
{% elif c == 3 %}    INC LR1 129 ;;
{% endif %}{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} {{ ['LR0', 'LR3', 'LR6', 'LR1'][c] }} ; INC LR5 1 ;;
{% endfor %}
{% endif %}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
{% if chunks == 2 and in0_d1 % 128 == 0 %}
    DEC LR8 1 ; SET LR5 CR0 ; DEC LR2 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    INC LR5 126 ;;
fast_row:
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR8 {{ ds }} ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR8 {{ ds }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BLT.S LR8 LR5 fast_row ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR8 {{ ds }} ; INC LR8 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR8 {{ ds }} ; DEC LR15 128 ; INC LR2 1 ;;
{% else %}
row:
    SET LR4 LR2 ; SET LR5 LR11 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if chunks > 4 %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR8 {{ ds }} ; INC LR4 1 ; INC LR5 1 ;;
{% else %}
    MULT.RC.VV {{ ['LR0', 'LR3', 'LR6', 'LR1'][c] }} R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR8 {{ ds }} ; INC LR4 1 ;;
{% endif %}
{% endfor %}
    SET LR2 LR4 ; DEC LR15 1 ; INC LR8 1 ;;
    BEQ LR15 CR0 activate ;;
    BLT.S LR8 LR3 row ;;
{% endif %}
activate:
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% if act_out0 == 'sigmoid' %}
    LD.MULT R0 LR13 {{ cr.b }} ; SET LR4 LR13 ;;
    INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% else %}
{% if n >= 96 %}
    SET LR1 CR0 ;;
    INC LR1 17 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 16 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %} ;;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 18 ; INC LR4 6 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR4 2 ; LD.MULT R0 LR4 {{ cr.b }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.full }}.H ; ACC.ADD ;;
{% endif %}
{% endif %}
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; DEC LR12 1 ;;
{% for c in range(chunks) %}
    INC LR11 1 ;;
{% endfor %}
    BLT.S CR0 LR12 channel ;;
    ADD LR14 LR14 {{ cr.batch_span }} ;;
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
