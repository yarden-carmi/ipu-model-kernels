{# One lane per output channel; reuse the input row for 128 consecutive K taps. #}
{% set ktail = s0_k % 128 %}
{% macro weight_next() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro stream(label, count) %}
    {# The load slot can issue only one load, so prime scalar and weight separately. #}
    SET LR3 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ weight_next() }} ; DEC LR3 1 ;;
{% if count > 1 %}
{{ label }}:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ weight_next() }} ; BLT.S LR3 {{ cr.limit if count == 128 else cr.tail_limit }} {{ label }} ;;
{% endif %}
    {{ mac('LR3') }} ; INC LR3 1
{%- endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; DEC LR8 1 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 LR12 ; SET LR6 {{ cr.tiles }} ;;
tile:
    SET LR2 LR8 ; {{ weight_next() }} ; SET LR9 LR11 ;;
    {{ mac('CR1', true) }} ;;
{% if s0_k >= 128 %}
chunk:
    {{ stream('lane', 128) }} ; DEC LR9 1 ; BGT.S LR9 CR1 chunk ;;
{% endif %}
{% if ktail %}
    {{ stream('tail_lane', ktail) }} ;;
{% endif %}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
{% endif %}
    {{ store(cr.full) }} ; BNE LR6 CR0 tile ;;
{% if s0_n % 128 %}
    B next_row ;;
tail:
    {{ store(cr.tail) }} ;;
next_row:
{% endif %}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BGT.S LR10 CR1 row ;;
    HALT ;;
