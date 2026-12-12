{# A complete RHS pack is four pairs and one singleton. The odd
   product consumes the current row while the load replaces it. #}
{% macro product(slot) -%}
    MULT.RC.VE {{ slot }} LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR12 64 ; INC LR13 127 ; INC LR14 9 ;;
    INC LR15 119 ;;
batch:
    SET LR4 CR0 ;;
row:
    SET LR6 LR5 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{ cr.k }} ; DEC LR7 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pack_check:
    BLT.S LR10 LR14 fringe ;;
    BGE.S LR7 LR15 fringe ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
{% for pair in range(4) %}
    {{ product('LR0') }} INC LR6 1 ;;
    {{ product('LR12') }} LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
{% endfor %}
    {{ product('LR0') }} INC LR6 1 ; DEC LR10 9 ; BEQ LR10 LR14 finish ;;
    BEQ LR7 LR13 next_chunk ;;
    B pack_check ;;

{# Cross an A-row boundary or finish a short RHS pack in place. #}
fringe:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    {{ product('LR8') }} INC LR9 1 ; DEC LR10 1 ; BEQ LR10 CR1 finish ;;
    INC LR8 64 ;;
    BLT.S LR8 LR13 fringe_pack ;;
    SET LR8 CR0 ; INC LR6 1 ;;
fringe_pack:
    BNE LR9 LR14 fringe_chunk ;;
    SET LR9 CR0 ; SET LR8 CR0 ; INC LR6 1 ;;
fringe_chunk:
    BEQ LR7 LR13 next_chunk ;;
    BEQ LR9 CR0 pack_check ;;
    B fringe ;;
next_chunk:
    SET LR7 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR7 1 ; BEQ LR9 CR0 pack_check ;;
    B fringe ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.m }} row ;;
    ADD LR5 LR5 {{ cr.bstep }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} batch ;;
    HALT ;;
