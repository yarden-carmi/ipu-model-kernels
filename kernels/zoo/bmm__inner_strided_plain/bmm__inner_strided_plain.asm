{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro prefetch() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;
{%- endmacro %}
{% macro finish(half) %}
    {{ mac() }} INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.dot }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
head:
    SET LR6 LR1 ; SET LR7 {{ cr.s0_m }} ;;
query:
    SET LR8 CR0 ;;
tile:
    SET LR12 LR6 ; SET LR10 LR2 ; SET LR13 {{ cr.s0_k }} ;;
    ADD LR9 LR3 LR8 ; SET LR11 LR2 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR11 61 ; DEC LR10 1 ;;
    {{ mac(true) }} {{ prefetch() }} INC LR10 1 ;;
reduce:
    {{ mac() }} {{ prefetch() }} INC LR10 1 ; BLT.S LR10 LR11 reduce ;;
    DEC LR13 64 ;;
    BEQ LR13 CR0 dot_done ;;
    {{ mac() }} INC LR10 1 ;;
    INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 next_chunk ;;
    INC LR12 1 ;;
next_chunk:
    LD.MULT R0 LR12 {{ cr.in0 }} ; SET LR11 LR10 ;;
    {{ prefetch() }} INC LR11 61 ; DEC LR10 1 ; B reduce ;;
dot_done:
    INC LR8 1 ;;
    BEQ LR8 {{ cr.tiles }} tail ;;
    {{ finish('L') }}
    INC LR4 1 ; B tile ;;
tail:
    {{ finish('H') }}
    INC LR4 1 ; ADD LR6 LR6 {{ cr.arows }} ; DEC LR7 1 ; BNE LR7 CR1 query ;;
    DEC LR15 1 ; BEQ LR15 CR1 done ;;
    ADD LR3 LR9 CR1 ; ADD LR2 LR2 {{ cr.s0_k }} ; SET LR11 CR0 ;;
    INC LR11 128 ;;
normalize_head:
    BLT.S LR2 LR11 next_head ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize_head ;;
next_head:
    DEC LR5 1 ; BNE LR5 CR1 head ;;
    ADD LR1 LR1 LR14 ; SET LR2 CR0 ; SET LR5 {{ cr.out0_d1 }} ;;
    B head ;;
done:
    HALT ;;
