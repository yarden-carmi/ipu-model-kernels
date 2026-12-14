{# out = in0 * reciprocal(in1). in1 is a row of 512 (chunks of 128 lanes). The reciprocal of each in1 chunk is computed
   as S * recip(S * x) with S = 2^16, so a subnormal (or zero) grid value never meets the reciprocal's epsilon; the
   result is stored once to scratch, loaded into R_CYCLIC (4 slots of 128), and every in0 row multiplies the slot of its chunk. #}
{% set chunks = (out0_d2 + 127) // 128 %}
{% set total = out0_d0 * out0_d1 * chunks %}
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
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ;;
    LD.LUT 0 {{ cr.lut_reciprocal }} LR10 ;;
{% for i in range(1, 5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR10 ; INC LR10 1 ;;
{% endfor %}
{% for c in range(chunks) %}
{{ num('LR5', c) }}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip_inv }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.recip_inv }} LR{{ 6 + c }} ;;
    MULT.RC.VE LR{{ 6 + c }} {{ cr.scale_up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR5 ;;
{% endfor %}
{% for c in range(chunks) %}
{{ num('LR' ~ (6 + c), 128 * c) }}
{% endfor %}
{% for c in range(chunks) %}
{{ num('LR5', c) }}
    LD.MULT.CYCLIC LR5 {{ cr.recip }} LR{{ 6 + c }} ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR2 1 ;;
{{ num('LR3', total - 2) }}
loop:
{% for c in range(chunks) %}
    MULT.RC.VV LR{{ 6 + c }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% if loop.last %} ; BLT.S LR2 LR3 loop{% endif %} ;;
{% endfor %}
    HALT ;;
