{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR9 {{ cr.batches }} ;;
{% if act_out0 not in ['sigmoid', 'quick_gelu'] and n >= 96 %}
    SET LR4 LR13 ;;
    INC LR4 3 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    INC LR1 32 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endif %}
batch:
    SET LR7 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.channels }} ;;
channel:
    SET LR15 {{ cr.pitch }} ; SET LR14 CR0 ;;
tile:
    ADD LR4 LR2 LR14 ; SET LR1 CR0 ;;
    LD.MULT R0 LR7 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    SET LR8 CR0 ;;
    {% if in0_d1 % 128 %}
    {% if in0_d1 > 128 %}DEC LR15 1 ; BEQ LR15 CR0 short_rows ;; INC LR15 1 ;;{% endif %}
    INC LR8 {{ 127 if in0_d1 >= 128 else in0_d1 - 1 }} ; B rows_start ;;
short_rows:
    INC LR15 1 ; INC LR8 {{ in0_d1 % 128 - 1 }} ;;
rows_start:
    {% else %}
    INC LR8 127 ;;
    {% endif %}
    SET LR5 LR11 ; LD.MULT R0 LR11 {{ cr.w }} ;;
row_dot:
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM LR1 {{ ds }} ; INC LR4 1 ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.w }}{% else %} ; BEQ LR8 CR0 row_dot_done{% endif %} ;;
{% endfor %}
    SET LR5 LR11 ; INC LR1 1 ; DEC LR8 1 ; LD.MULT R0 LR11 {{ cr.w }} ; B row_dot ;;
row_dot_done:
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
{% if n >= 96 and act_out0 != 'quick_gelu' %}
    SET LR1 CR0 ;;
    INC LR1 33 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.full }}.H {{ cr.guard }} LR1 ;;
{% endif %}
    LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if n >= 96 and act_out0 != 'quick_gelu' %}
    SET LR4 LR13 ;;
    INC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.b }} ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.b }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% for i in range(31) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ cr.qf_out0 }}.L {{ cr.guard }} LR1 ;;
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 32 ;;
    LD.MULT R0 LR1 {{ cr.guard }} ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;
{% for i in range(32) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if not loop.last %}; INC LR1 1 {% endif %} ;;
    {% if not loop.last %}LD.MULT.CYCLIC LR1 {{ cr.guard }} LR0 ;;{% endif %}
{% endfor %}
    SET LR1 CR0 ; SET LR4 LR13 ;;
    INC LR1 34 ; INC LR4 6 ;;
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
    DEC LR15 1 ;;
    BEQ LR15 CR0 last ;;
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 not in ['sigmoid', 'quick_gelu'] and n >= 96 else 'generic' }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% for c in range(chunks) %}
    INC LR14 64 ;;
    INC LR14 64 ;;
{% endfor %}
    B tile ;;
last:
    ACTIVATE.QUANTIZE {{ 'identity' if act_out0 not in ['sigmoid', 'quick_gelu'] and n >= 96 else 'generic' }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC LR7 1 ; DEC LR12 1 ;;
    INC LR11 {{ chunks }} ; BLT.S CR0 LR12 channel ;;
    ADD LR2 LR2 {{ cr.batch_span }} ; DEC LR9 1 ;;
    BLT.S CR0 LR9 batch ;;
    HALT ;;
