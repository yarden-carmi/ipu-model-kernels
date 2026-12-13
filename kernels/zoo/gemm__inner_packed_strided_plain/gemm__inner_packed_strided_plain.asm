{# Each lane owns one output channel. Broadcast the input scalar while
   streaming the corresponding weight vector one word ahead. #}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; DEC LR8 1 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ; {{ load_weight() }} ;;
    {{ mac('CR1', true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
chunk:
    SET LR3 CR0 ; {{ load_weight() }} ;;
    DEC LR3 1 ;;
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ load_weight() }} ; BLT.S LR3 {{ cr.limit }} lane ;;
    {{ mac('LR3') }} ; INC LR3 1 ; DEC LR9 1 ; BEQ LR9 CR1 residual ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B chunk ;;
residual:
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; DEC LR6 1 ;;
{% if s0_n % 128 %}
    BEQ LR6 CR0 tail ;;
{% endif %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
    {{ store(cr.full) }} ; BNE LR6 CR0 tile ;;
{% if s0_n % 128 %}
    B next_row ;;
tail:
    {{ store(cr.tail) }} ;;
next_row:
{% endif %}
    ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BGT.S LR10 CR1 row ;;
    HALT ;;
