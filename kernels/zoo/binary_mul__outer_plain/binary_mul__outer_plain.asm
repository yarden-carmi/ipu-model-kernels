{% macro multiply() -%}
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
{%- endmacro %}
{% macro store(ptr) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}
{%- endmacro %}
{% macro fast_column(final=false) %}
{% for i in range(12) %}
    {{ multiply() }} ; INC LR4 1
    {% if i < 4 %}; LD.MULT.CYCLIC LR3 {{ cr.bias }} LR{{ 8+i }}{% endif %} ;;
    MULT.RC.VE LR{{ 8+i%4 }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; {{ store('LR4') }}
    {% if not final or i != 11 %}; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %}
    {% if i < 4 %}; INC LR3 1{% endif %}
    {% if not final and i == 11 %}; BLT.S LR4 LR15 fast_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
    BNE {{ cr.fast }} CR0 fast_setup ;;
column:
    SET LR6 LR1 ; ADD LR8 LR1 {{ cr.chunks }} ;;
chunk:
    SET LR4 LR6 ; ADD LR5 LR6 {{ cr.channel_span }} ; LD.MULT R1 LR3 {{ cr.bias }} ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR4 LR5 last_channel ;;
row:
    {{ multiply() }} ; SET LR7 LR4 ; ADD LR4 LR4 {{ cr.chunks }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; {{ store('LR7') }} ; BLT.S LR4 LR5 row ;;
last_channel:
    {{ multiply() }} ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; {{ store('LR4') }} ; INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 LR8 chunk ;;
    ADD LR1 LR1 {{ cr.column_rows }} ; BNE LR3 {{ cr.bias_rows }} next_column ;;
    SET LR3 CR0 ;;
next_column:
    BLT.S LR1 {{ cr.rows }} column ;;
    HALT ;;
fast_setup:
    SET LR12 CR1 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SUB LR4 LR0 LR12 ; SET LR9 LR2 ; ADD LR10 LR2 LR2 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    ADD LR11 LR10 LR2 ; BLT.S LR15 CR0 fast_last ;;
fast_loop:
    {{ fast_column() }}
fast_last:
    {{ fast_column(true) }}
    HALT ;;
