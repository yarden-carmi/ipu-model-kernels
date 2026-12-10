{# One key feature row supplies 128 token columns. Stream it one load
   ahead while the query row stays in R0. Only K=256 needs two chunks. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_key() -%}
    LD.MULT.CYCLIC LR12 {{ cr.in1 }} LR0 ; ADD LR12 LR12 {{ cr.steps }}.H ;
{%- endmacro %}
{% macro finish(half) %}
    ACTIVATE.QUANTIZE identity {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.dot }} ;;
    MULT.VE LR15 {{ cr.eighth }} 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;
    INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.heads }}.L ; SET LR5 {{ cr.heads }}.H ;;
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
head:
    SET LR6 LR1 ; SET LR8 {{ cr.sizes }}.L ;;
row:
    SET LR7 LR3 ; SET LR10 {{ cr.tiling }}.L ;;
tile:
    SUB LR12 LR7 {{ cr.steps }}.H ; SET LR14 LR2 ; ADD LR15 LR2 {{ cr.block }}.L ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    DEC LR14 1 ; {{ next_key() }} ;;
    {{ mac(true) }} {{ next_key() }} INC LR14 1 ; SET LR13 LR6 ;;
reduce:
    {{ mac() }} {{ next_key() }} INC LR14 1 ; BLT.S LR14 LR15 reduce ;;
    BEQ {{ cr.block }}.H CR1 last_mac ;;
    BNE LR13 LR6 last_mac ;;
    {{ mac() }} {{ next_key() }} INC LR13 1 ; INC LR14 1 ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR15 {{ cr.block }}.L ; SET LR14 CR0 ;;
    DEC LR14 1 ;;
    B reduce ;;
last_mac:
    {{ mac() }} INC LR14 1 ; SET LR15 CR0 ; BEQ LR10 CR1 tail ;;
    INC LR15 128 ;;
    {{ finish('L') }}
    INC LR7 1 ; DEC LR10 1 ; B tile ;;
tail:
    INC LR15 128 ;;
    {{ finish('H') }}
    ADD LR6 LR6 {{ cr.steps }}.L ; DEC LR8 1 ; BGT.S LR8 CR1 row ;;
    DEC LR4 1 ; BEQ LR4 CR1 done ;;
    DEC LR5 1 ; ADD LR2 LR2 {{ cr.sizes }}.H ; ADD LR3 LR3 {{ cr.tiling }}.H ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
normalize:
    BLT.S LR2 LR15 next_head ;;
    SUB LR2 LR2 LR15 ; INC LR1 1 ; B normalize ;;
next_head:
    BNE LR5 CR0 head ;;
    ADD LR1 LR1 LR11 ; SET LR2 CR0 ; SET LR5 {{ cr.heads }}.H ; B head ;;
done:
    HALT ;;
