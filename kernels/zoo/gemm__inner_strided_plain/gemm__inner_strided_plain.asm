{# Traverse the merge view in logical order while preserving its physical cursor. #}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% if k % in0_d3 == 0 and in0_d3 == 64 %}
{% macro fast_mac(branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR7 CR0 ; SET LR14 CR0 ;;
    DEC LR7 1 ; SET LR12 CR0 ;;
fast_row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
fast_tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR15 LR1 ;;
    SET LR9 LR12 ; SET LR13 LR14 ;;
fast_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR9 1 ; SET LR3 LR7 ; DEC LR15 1 ;;
{% for group in range(2) %}
{% for i in range(32) %}
    {{ fast_mac(' ; ADD LR2 LR2 ' ~ cr.in0_d1 if group == 1 and i == 31 else '') }}
{% endfor %}
{% endfor %}
    BNE LR9 {{ cr.in0_d2 }} fast_advance ;;
    SET LR9 CR0 ; SUB LR2 LR2 {{ cr.rewind }} ; INC LR13 1 ;;
    INC LR2 1 ;;
    BNE LR13 {{ cr.in0_d1 }} fast_advance ;;
    SET LR13 CR0 ; ADD LR2 LR2 {{ cr.batch_step }} ;;
fast_advance:
    BNE LR15 CR0 fast_chunk ;;
    DEC LR6 1 ; BEQ LR6 CR1 fast_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B fast_tile ;;
fast_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; SET LR12 LR9 ;;
    SET LR14 LR13 ; DEC LR10 1 ; BNE LR10 CR1 fast_row ;;
    HALT ;;
{% elif k % in0_d3 == 0 %}
{# Walk the logical merge view one physical row at a time, retaining the
   token and head cursors across output rows. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR7 {{ cr.last_lane }} ; SET LR14 CR0 ;;
    SET LR12 CR0 ;;
    DEC LR7 1 ;;
aligned_row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
aligned_tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR15 LR1 ;;
    SET LR9 LR12 ; SET LR13 LR14 ;;
aligned_chunk:
    SET LR3 CR0 ; DEC LR15 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR3 1 ;;
aligned_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ; BLT.S LR3 LR7 aligned_lane ;;
    INC LR9 1 ; ADD LR2 LR2 {{ cr.in0_d1 }} ;;
    BNE LR9 {{ cr.in0_d2 }} aligned_advance ;;
    SET LR9 CR0 ; SUB LR2 LR2 {{ cr.rewind }} ; INC LR13 1 ;;
    INC LR2 1 ;;
    BNE LR13 {{ cr.in0_d1 }} aligned_advance ;;
    SET LR13 CR0 ; ADD LR2 LR2 {{ cr.batch_step }} ;;
aligned_advance:
    BNE LR15 CR0 aligned_chunk ;;
    DEC LR6 1 ; BEQ LR6 CR1 aligned_last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B aligned_tile ;;
aligned_last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; SET LR12 LR9 ;;
    SET LR14 LR13 ; DEC LR10 1 ; BNE LR10 CR1 aligned_row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR9 LR12 ; SET LR13 LR14 ; SET LR15 {{ cr.k }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR3 1 ;;
scalar:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ; DEC LR15 1 ;;
    BNE LR3 {{ cr.last_lane }} advance ;;
    SET LR3 CR0 ; INC LR9 1 ; ADD LR2 LR2 {{ cr.in0_d1 }} ;;
    DEC LR3 1 ;;
    BNE LR9 {{ cr.in0_d2 }} advance ;;
    SET LR9 CR0 ; SUB LR2 LR2 {{ cr.rewind }} ; INC LR13 1 ;;
    INC LR2 1 ;;
    BNE LR13 {{ cr.in0_d1 }} advance ;;
    SET LR13 CR0 ; ADD LR2 LR2 {{ cr.batch_step }} ;;
advance:
    BEQ LR15 CR0 tile_done ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; B scalar ;;
tile_done:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ;;
    INC LR3 1 ; SET LR12 LR9 ; SET LR14 LR13 ;;
    SET LR11 LR3 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
{% endif %}
