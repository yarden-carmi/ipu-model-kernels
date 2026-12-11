{% set chunks = (s0_n + 127) // 128 %}
{% set full = cr.ds_f ~ '.L' %}
{# The tiled call presents compact Q and K as consecutive token planes. #}
{% set tiled = in0_d2 == s0_b * 64 %}
{% set stride = (in0_d2 + 127) // 128 %}
{% set kbase = stride * s0_m if tiled else in0_d2 // 384 %}
{% set rotate = not tiled and (in0_d2 // 192) % 2 %}
{% set one = cr.ds_t ~ '.H' %}
{% set q = cr.q_s ~ '.L' %}
{% set u = cr.q_s ~ '.H' %}
{% set centered = cr.ds_f ~ '.H' %}
{% macro ds(i) %}{{ cr.ds_t ~ '.L' if i == chunks - 1 else full }}{% endmacro %}
{% macro lut(table) %}
    SET LR13 CR0 ;;
    DEC LR13 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}
{% macro dotword(mask) %}
    MULT.RC.VV LR3 R1 {{ mask }} LR0 {{ full }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ full }}
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.MASK LR0 {{ cr.mask }} ; INC LR1 128 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR4 {{ s0_b }} ;;
    SET LR15 CR0 ; SET LR10 CR0 ; SET LR3 CR0 ;;
{% for bit in range(23, -1, -1) %}
{% if 2 ** bit <= kbase %}
    {% if 2 ** (bit + 1) <= kbase %} ADD LR15 LR15 LR15 ;; {% endif %}
    {% if kbase // (2 ** bit) % 2 %} INC LR15 1 ;; {% endif %}
{% endif %}
{% endfor %}
{% if rotate %}
    INC LR3 64 ;;
{% endif %}
    DEC LR10 1 ; SET LR12 CR0 ;;
    INC LR12 {{ 2 * chunks }} ;;
{% macro maxrow(fmt, lo=false) %}
    SET LR9 CR0 ;;
{% if lo %}    INC LR9 {{ chunks }} ; ADD LR13 LR12 CR1 ;;
{% endif %}
{% for i in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ fmt }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(i) }} ; INC LR9 1 {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ fmt }} {{ cr.tmp }} {{ 'LR13' if lo else 'LR12' }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro head(parity) %}
{% set key_parity = (rotate + parity) % 2 %}
head_{{ parity }}:
    SET LR5 LR2 ; SET LR6 CR0 ; SET LR11 CR0 ;;
{% for j in range((s0_m + 254) // 255) %}
    INC LR6 {{ 255 if (j+1)*255 <= s0_m else s0_m - j*255 }} ;;
{% endfor %}
    DEC LR11 1 ;;
query_{{ parity }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR7 LR15 ; SET LR9 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 {{ chunks }} ;;
{% if rotate %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR1 ;;
{% endif %}
{% for i in range(chunks) %}
{% set count = 128 if i < chunks - 1 else s0_n - i * 128 %}
    LD.MULT R1 LR7 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR13 CR0 ;;
    DEC LR8 1 {% if count > 3 %}; INC LR13 {{ count - 3 }}{% elif count == 2 %}; DEC LR13 1{% endif %} ;;
{% if count > 1 %}
dot_{{ parity }}_{{ i }}:
    {{ dotword(1 + key_parity) }} ; INC LR7 {{ stride }} ; INC LR8 1 ; LD.MULT R1 LR7 {{ cr.in0 }} ; BLT.S LR8 LR13 dot_{{ parity }}_{{ i }} ;;
{% endif %}
    {{ dotword(1 + key_parity) }} ; INC LR8 1 ; INC LR7 {{ stride }} ; ACTIVATE.QUANTIZE identity {{ ds(i) }} {{ q }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR11 {{ cr.bias }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds(i) }} {{ q }} {{ cr.tmp }} LR14 ;;
    INC LR9 1 ; INC LR14 1 ;;
{% endfor %}
{{ maxrow(q) }}
{# Recenter the split logits before exponentiation. The floor is below
   the underflow point of exp(x/8) and bounds the residual of distant keys. #}
    LD.MULT R1 LR12 {{ cr.tmp }} ; SET LR9 CR0 ; SET LR14 CR0 ; ADD LR7 LR1 LR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.floor }} LR7 ;;
{% if chunks > 1 %}    INC LR14 {{ chunks - 1 }} ;;
{% endif %}
{% for i in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.tmp }} ; INC LR14 1 ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ ds(i) }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds(i) }} {{ centered }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ centered }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds(i) }} {{ centered }} {{ cr.tmp }} LR14 ;;
    INC LR9 1 ;;
{% endfor %}
{{ maxrow(centered) }}
{{ maxrow(centered, true) }}
{{ lut(cr.lut_exp2) }}
    SET LR9 CR0 ; ADD LR13 LR12 CR1 ; SET LR14 CR0 ;;
{% if chunks > 1 %}    INC LR14 {{ chunks - 1 }} ;;
{% endif %}
{% for i in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds(i) }} {{ centered }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.tmp }} ;;
    MULT.EE LR1 {{ cr.log2e }} 0 LR0 {{ ds(i) }} {{ centered }} ; ACC.SUB ; LD.MULT R0 LR14 {{ cr.tmp }} ; INC LR14 1 ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds(i) }} {{ centered }} ; ACC.ADD ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 {{ cr.log2e }} 0 LR0 {{ ds(i) }} {{ centered }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds(i) }} {{ u }} {{ cr.tmp }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR9 CR0 ;;
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds(i) }} {{ u }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(i) }} ; INC LR9 1 {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ u }} {{ cr.tmp }} LR12{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR12 {{ cr.tmp }} ; SET LR9 CR0 ;;
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds(i) }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds(i) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR9 1 ;;
{% endfor %}
    INC LR5 {{ stride }} ; DEC LR6 1 ; BLT.S CR1 LR6 query_{{ parity }} ;;
    DEC LR4 1 ; BEQ LR4 CR1 done ;;
{% if parity or key_parity %}
    {% if parity %} INC LR2 1 ; {% endif %} {% if key_parity %} INC LR15 1 ; {% endif %} B head_{{ 1 - parity }} ;;
{% else %}
    B head_{{ 1 - parity }} ;;
{% endif %}
{% endmacro %}
{{ head(0) }}
{{ head(1) }}
done:
    HALT ;;
