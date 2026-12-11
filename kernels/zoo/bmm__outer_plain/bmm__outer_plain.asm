{% macro mac(first=false) -%}
    {# Both multiplicands share the format of this MULT. #}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR4 {{ cr.heads }} ; SET LR5 LR3 ; SET LR12 {{ cr.col_lanes }}.H ;;
head:
    SET LR6 {{ cr.n }} ;;
col:
    SET LR7 CR0 ;;
tile:
    SET LR8 LR2 ; SET LR9 LR5 ; SET LR10 LR12 ;;
    ADD LR8 LR8 LR7 ; SET LR11 {{ cr.k }} ;;
    INC.MODP2 LR10 CR0 7 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    {{ mac(true) }} ADD LR8 LR8 {{ cr.mtiles }} ; DEC LR11 1 ;;
    INC LR10 1 ; BEQ LR11 CR0 store ;;
    BLT.S LR10 LR15 block ;;
    INC LR9 1 ;;
next_rhs:
    SET LR10 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
block:
    {# A RHS row holds up to 128 consecutive reduction terms. Peel its
       final MAC so the pipelined loop never loads A beyond the tile. #}
    ADD LR13 LR10 LR11 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    BLT.S LR13 LR15 bounded ;;
    SET LR13 LR15 ;;
bounded:
    SUB LR11 LR11 LR13 ; DEC LR13 1 ;;
    ADD LR11 LR11 LR10 ; DEC LR10 1 ; BEQ LR10 LR13 last_mac ;;
    DEC LR13 2 ;;
inner:
    {{ mac() }} LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.mtiles }} ; INC LR10 1 ; BLT.S LR10 LR13 inner ;;
last_mac:
    {{ mac() }} INC LR10 1 ; INC LR9 1 ; ADD LR8 LR8 {{ cr.mtiles }} ; BNE LR11 CR0 next_rhs ;;
store:
    INC LR7 1 ;;
    BEQ LR7 {{ cr.mtiles }} store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
    INC LR1 1 ;;
    BLT.S LR7 {{ cr.mtiles }} tile ;;
    BLT.S LR12 LR15 odd_col ;;
    ADD LR5 LR5 {{ cr.col_steps }}.H ; SET LR12 CR0 ; B column_advanced ;;
odd_col:
    ADD LR5 LR5 {{ cr.col_steps }}.L ; SET LR12 {{ cr.col_lanes }}.L ;;
column_advanced:
    DEC LR6 1 ; BNE LR6 CR1 col ;;
    ADD LR2 LR2 {{ cr.astep }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR3 LR3 {{ cr.group_stride }} ; DEC LR14 1 ; BNE LR14 CR1 group ;;
    HALT ;;
