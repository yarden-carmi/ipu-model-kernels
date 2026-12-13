{# Output channels occupy the lanes; broadcast one scalar from the original
   input row while prefetching the next vector of weights. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endmacro %}
{% macro mac(src, first=false) %}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}

    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 LR11 ;;
batch:
    SET LR9 {{ cr.in0_d2 }} ;;
token:
    SET LR7 LR15 ; SET LR4 {{ cr.minusone }} ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR6 {{ cr.chunks }} ;;
    {{ mac('CR1', true) }} ;;
chunk:
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 {{ cr.minusone }} ;;
    {{ weight() }} ;;
{% if in0_d3 > 1 %}
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ weight() }} ; BLT.S LR3 {{ cr.lane_limit }} lane ;;
{% endif %}
    {{ mac('LR3') }} ; INC LR3 1 ; ADD LR2 LR2 LR14 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
{% if n % 128 %}
    BEQ LR7 CR1 tail ;;
{% endif %}
    {{ store(cr.full) }} ; INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 tile ;;
{% if n % 128 %}
    B token_done ;;
tail:
    {{ store(cr.tail) }} ; INC LR5 1 ;;
token_done:
{% endif %}
    INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR1 token ;;
    ADD LR8 LR8 LR13 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
