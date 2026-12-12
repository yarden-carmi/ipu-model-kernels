    BEQ {{ cr.quad }}.L CR0 quad_init ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ;;
row:
    SET LR8 LR2 ; SET LR9 CR0 ;;
tile:
    BEQ {{ cr.chunks }}.L CR1 fast_tile ;;
    SET LR10 CR0 ; SET LR11 {{ cr.n }} ;;
    SUB LR11 LR11 LR9 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR11 LR12 tile_size ;;
    SET LR11 LR12 ;;
tile_size:
    SET LR13 LR8 ; SET LR14 CR0 ;;
column:
    SET LR15 LR6 ; SET LR12 LR13 ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.widths }}.H ; INC LR15 1 ; INC LR12 1 ; SET LR14 CR1 ;;
chunk:
    BEQ LR14 {{ cr.chunks }}.L col_done ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR10 {{ cr.widths }}.L ; INC LR15 1 ; INC LR12 1 ; INC LR14 1 ; B chunk ;;
col_done:
    ADD LR13 LR13 {{ cr.chunks }}.L ; INC LR10 1 ; BLT.S LR10 LR11 column ;;
    ADD LR9 LR9 LR11 ; BLT.S LR9 {{ cr.n }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR6 LR6 {{ cr.astep }} ; INC LR7 1 ; BLT.S LR7 {{ cr.m }} row ;;
    INC LR1 {{ 1 }} ; ADD LR2 LR2 {{ cr.bstep }} ; INC LR3 1 ; BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;
    INC LR4 1 ; SET LR8 LR13 ; B tile ;;
fast_tile:
    SET LR10 CR0 ; SET LR11 {{ cr.n }} ;;
    SUB LR11 LR11 LR9 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR11 LR12 fast_size ;;
    SET LR11 LR12 ;;
fast_size:
    DEC LR10 1 ; DEC LR11 1 ; SET LR13 LR8 ;;
    DEC LR13 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR13 1 ; BEQ LR11 CR0 fast_last ;;
    DEC LR11 2 ;;
fast_col:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.widths }}.H ; LD.MULT R0 LR13 {{ cr.in1 }} ; INC LR13 1 ; INC LR10 1 ; BLT.S LR10 LR11 fast_col ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.widths }}.H ; INC LR10 1 ; ADD LR9 LR9 LR12 ;;
    BLT.S LR9 {{ cr.n }} fast_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR6 LR6 {{ cr.astep }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.m }} row ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.bstep }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
fast_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; SET LR8 LR13 ;;
    INC LR4 1 ; INC LR8 1 ; B tile ;;

{# Four full output tiles per block. The first MAC of each tile stores
   the previous tile, while the last MAC preloads the next RHS row. #}
{% macro qt(i, lane, nextlane) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.widths }}.H ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 {% if i > 0 %}; INC LR4 1 {% endif %};;
quad_loop_{{ i }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.widths }}.H ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; INC {{ lane }} 1 ; BLT.S {{ lane }} LR9 quad_loop_{{ i }} ;;
{% if i < 3 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.widths }}.H ; LD.MULT R0 LR7 {{ cr.in1 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR7 1 ; INC {{ lane }} 1 ; SET {{ nextlane }} CR0 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.widths }}.H ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC {{ lane }} 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.quad }}.H quad_next_block ;;
{% endif %}
{% endmacro %}
quad_init:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
    INC LR9 125 ; DEC LR4 1 ;;
quad_head:
    SET LR5 CR0 ; SET LR6 LR1 ;;
quad_row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR7 LR2 ; SET LR10 CR0 ; INC LR4 1 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR8 CR0 ;;
quad_block:
    {{ qt(0, 'LR8', 'LR11') }}
    {{ qt(1, 'LR11', 'LR8') }}
    {{ qt(2, 'LR8', 'LR11') }}
    {{ qt(3, 'LR11', 'LR8') }}
    ADD LR6 LR6 {{ cr.astep }} ; INC LR5 1 ; BLT.S LR5 {{ cr.chunks }}.H quad_row ;;
    INC LR1 1 ; ADD LR2 LR2 {{ cr.bstep }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.b }} quad_head ;;
    HALT ;;
quad_next_block:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR8 CR0 ; INC LR4 1 ; INC LR7 1 ;;
    B quad_block ;;
