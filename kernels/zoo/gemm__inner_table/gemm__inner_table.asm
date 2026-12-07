{% macro coeff() -%}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(more) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 {% if more %}; {{ coeff() }} ; BLT.S LR3 LR7 taps{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR13 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro lut_row(i) %}
    LD.LUT {{ i }} {{ cr.lut }} LR10 ;;
    INC LR10 1 ;;
{% endmacro %}
{% macro chunk(last, i) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR7 {{ 'LR11' if last else 'LR14' }} ;;
    {{ coeff() }} ; BLT.S LR7 LR3 last_tap_{{ i }} ;;
taps_{{ i }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; {{ coeff() }} ; BLT.S LR3 LR7 taps_{{ i }} ;;
last_tap_{{ i }}:
    {{ mac(false) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR8 CR0 ; DEC LR5 1 ; SET LR13 CR0 ;;
{% for i in range(5) %}
    {{ lut_row(i) }}
{% endfor %}
    LD.MULT R1 LR0 {{ cr.floor }} ; INC LR13 128 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR1 CR0 ;;
    DEC LR4 1 ; DEC LR1 1 ; INC LR6 {{ tiles }} ;;
tile:
    SET LR2 LR8 ;;
{% if bias %}
    LD.MULT R0 LR1 {{ cr.b }} ; INC LR1 1 ;;
{% endif %}
    MULT.VE LR0 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR2 1 ;;
{% for i in range(chunks) %}
    {{ chunk(loop.last, i) }}
{% endfor %}
    {# Save x as a main row and residual, avoiding a second dot product. #}
    ACTIVATE.QUANTIZE relu6 {{ cr.full_ds }}.L {{ cr.qf_pos }}.L {{ cr.pos }} LR0 ; SET LR10 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.pos }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.pos }} ;;
    INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.pos }} LR10 ;;
    {# GELU(x) = x + GELU(-x) for x >= 0. Use the negative-domain
       table for this correction, then again for the negative outputs. #}
    LD.MULT R0 LR0 {{ cr.pos }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_pos }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_correction }}.L CR0 LR15 ;;
    LD.MULT R0 LR10 {{ cr.pos }} ;;
    DEC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR10 {{ cr.pos }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR15 CR0 ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_correction }}.L ; ACC.ADD ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full_ds) }}
    B tile ;;
last_tile:
    {{ store(cr.tail_ds) }}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR12 1 ;;
    BNE LR12 CR0 row ;;
    HALT ;;
