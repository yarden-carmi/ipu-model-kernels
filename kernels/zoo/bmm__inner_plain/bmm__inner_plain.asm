{# One output vector per batch. Each RHS row has one live N-lane tail;
   the prescribed pack=2 layout leaves its absent second M item empty. #}
{% macro mac(src, first=false) -%}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.tails }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR8 {{ cr.groups }} ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR12 128 ;;
batch:
    SET LR11 {{ cr.k }} ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    {{ mac('CR0', true) }} ;;
    B chunk ;;
next_chunk:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
chunk:
    SET LR2 CR0 ; SET LR5 LR11 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    DEC LR2 1 ; BLT.S LR5 LR12 limit_ready ;;
    SET LR5 LR12 ;;
limit_ready:
    SUB LR11 LR11 LR5 ; DEC LR5 3 ; BEQ LR5 CR1 last ;;
stream:
    {{ mac('LR2') }} INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; BLT.S LR2 LR5 stream ;;
last:
    {{ mac('LR2') }} INC LR2 1 ; INC LR4 1 ; INC LR3 1 ; BNE LR11 CR0 next_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;
