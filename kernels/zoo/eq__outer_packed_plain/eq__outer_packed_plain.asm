{% set pitch = (2 * in0_d1 + 127) // 128 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set tail = (in0_d2 - 1) % 128 + 1 %}
{% macro num(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if n >= 2 ** (shift + 7) %}
{% for bit in range(7) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (n // (2 ** shift)) % 128 %}
    INC {{ reg }} {{ (n // (2 ** shift)) % 128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro gather(tag, gain) %}
{% if tail != 128 %}
    BEQ LR13 CR1 {{ tag }}_short_width ;;
{% endif %}
    {{ num('LR7', 128) }}
{% if tail != 128 %}
    BEQ CR0 CR0 {{ tag }}_width_ready ;;
{{ tag }}_short_width:
    {{ num('LR7', tail) }}
{{ tag }}_width_ready:
{% endif %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
{{ tag }}_gather:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    ADDB LRD8 LR3 ;;
    MULT.VE LR0 {{ gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; DEC LR7 1 ;;
    ADDBI LRD10 1 ; BEQ LR7 CR0 {{ tag }}_gathered ;;
    SET LR6 LR4 ;;
    {{ num('LR5', in0_d1) }}
    ADD LR5 LR5 LR3 ;;
    {{ num('LR12', 128) }}
{{ tag }}_normalize:
    BLT.S LR5 LR12 {{ tag }}_normalized ;;
    SUB LR5 LR5 LR12 ; INC LR6 1 ; BEQ CR0 CR0 {{ tag }}_normalize ;;
{{ tag }}_normalized:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADDB LRD8 LR5 ;;
    MULT.VE LR0 {{ gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; DEC LR7 1 ;;
    ADDBI LRD10 1 ;;
    {{ num('LR12', pitch) }}
    ADD LR4 LR4 LR12 ; BNE LR7 CR0 {{ tag }}_gather ;;
{{ tag }}_gathered:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    SET LR5 CR1 ; SET LR8 CR1 ;;
    INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR5 {{ cr.inf_mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR5 ;;
    SET LR3 CR0 ;;
    {{ num('LR15', in0_d0) }}
batch:
    {{ num('LR14', in0_d1) }}
height:
    SET LR4 LR2 ;;
    {{ num('LR13', chunks) }}
chunk:
    {{ gather('pos', cr.gain) }}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.inf_mask }}.H {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.inf_mask }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
{% if tail != 128 %}
    BEQ LR13 CR1 rewind_tail ;;
{% endif %}
    {{ num('LR12', 64 * pitch) }}
{% if tail != 128 %}
    BEQ CR0 CR0 rewind ;;
rewind_tail:
    {{ num('LR12', (tail // 2) * pitch) }}
rewind:
{% endif %}
    SUB LR4 LR4 LR12 ;;
    {{ gather('neg', cr.neg_gain) }}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    SET LR8 CR1 ; MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.inf_mask }}.H {{ cr.gate }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.gate }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.inf_mask }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR8 ;;
    SET LR5 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    INC LR5 1 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.gate }} ;;
    MULT.EE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if tail != 128 %}
    BEQ LR13 CR1 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% if tail != 128 %}
    BEQ CR0 CR0 stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
{% endif %}
    INC LR1 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 chunk ;;
    INC LR3 1 ; DEC LR14 1 ;;
    {{ num('LR12', 128) }}
    BLT.S LR3 LR12 no_wrap ;;
    SET LR3 CR0 ; INC LR2 1 ;;
no_wrap:
    BNE LR14 CR0 height ;;
    {{ num('LR12', ((in0_d2 + 1) // 2) * pitch - in0_d1 // 128) }}
    ADD LR2 LR2 LR12 ; SET LR3 CR0 ; DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
