{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% set reduce_tail = n > 128 and 0 < n % 128 <= 32 and chunks == 2 %}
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
    SET LR15 {{ cr.pitch }} ; SET LR2 LR14 ;;
{% if n <= 8 %}
    {# Reduce along K and write each result directly into its packed output lane. #}
    SET LR3 CR0 ;;
    INC LR3 {{ (128 // n) * n }} ;;
group:
    SET LR8 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
packed_row:
    SET LR7 CR0 ; SET LR5 CR0 ;;
packed_channel:
    SET LR4 LR2 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR8 {{ ds }} ; INC LR4 1 ; INC LR5 1 ;;
{% endfor %}
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR8 {{ cr.tail }}.H ; INC LR7 1 ;;
    INC LR8 1 ; BLT.S LR7 {{ cr.channel_ds }}.L packed_channel ;;
    DEC LR15 1 ; ADD LR2 LR2 {{ cr.batch_span }} ;;
    BEQ LR15 CR0 activate ;;
    BLT.S LR8 LR3 packed_row ;;
activate:
{% else %}
row:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.channel_ds }}.L ;;
tile:
    SET LR4 LR2 ; SET LR5 LR11 ;;
{% if reduce_tail %}
    BEQ LR12 CR1 reduce_tail ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.b }} ; DEC LR5 1 ; DEC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ;;
{% for c in range(chunks) %}
    SET LR1 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ [128, k - 128*c] | min - 3 if [128, k - 128*c] | min > 2 else 0 }} ;;
{% if [128, k - 128*c] | min == 2 %}    DEC LR8 1 ;;{% endif %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
{% if [128, k - 128*c] | min > 1 %}
    DEC LR1 1 ;;
dot_{{ c }}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR1 LR8 dot_{{ c }} ;;
    INC LR1 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 {% endif %} ;;
{% endfor %}
{% if reduce_tail %}
    B activate ;;
reduce_tail:
    {# Keep both input chunks resident and spend two full-width reductions per tail channel. #}
    SET LR8 CR0 ; SET LR6 CR0 ; SET LR3 CR0 ;;
    INC LR8 128 ; INC LR3 {{ n % 128 - 1 }} ; DEC LR6 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR8 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.w }} ;;
tail_dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM.FIRST LR6 {{ ds }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; INC LR6 1 ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR6 {{ ds }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; BLT.S LR6 LR3 tail_dot ;;
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
activate:
{% endif %}
{% endif %}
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
{% if n <= 8 %}
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE generic {{ cr.channel_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B group ;;
last:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% else %}
    DEC LR12 1 ;;
    BEQ LR12 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; SET LR11 LR5 ;;
    INC LR11 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 != 'sigmoid' and n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; DEC LR15 1 ; ADD LR2 LR2 {{ cr.batch_span }} ; BLT.S CR1 LR15 row ;;
{% endif %}
{% for c in range(chunks) %}
    INC LR14 1 ;;
{% endfor %}
    DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
