{% macro planes(scalar, first=false, dot=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if dot and p == 0 %} ; ADD LR11 LR11 {{ cr.pitch }} ; INC LR1 1{% elif dot %} ; BNE LR1 {{ cr.in0_d3 }} next{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if in0_d2 == 512 and in0_d3 == 64 and k == 768 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR15 {{ cr.rows }} ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
row_fast:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile_fast:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 CR0 ; SET LR11 LR6 ; SET LR3 LR8 ;;
    INC LR10 12 ;;
    SET LR12 LR7 ;;
segment_fast:
    SET LR1 {{ cr.in0_d3 }} ;;
dot_fast:
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR1 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR11 LR11 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR1 CR0 dot_fast ;;
    SUB LR11 LR11 {{ cr.headstep }} ; INC LR3 1 ; INC LR12 1 ;;
    DEC LR10 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} head_fast ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR3 LR14 segment_end_fast ;;
    SET LR3 CR0 ; INC LR11 1 ; B segment_end_fast ;;
head_fast:
    SET LR3 CR0 ; SET LR12 CR0 ; ADD LR11 LR11 {{ cr.headstep }} ;;
    SUB LR11 LR11 {{ cr.pitch }} ;;
    INC LR11 1 ;;
segment_end_fast:
    BNE LR10 CR0 segment_fast ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_fast ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile_fast ;;
last_fast:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR7 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 row_fast ;;
    HALT ;;
{% elif in0_d2 <= 128 and k % in0_d3 == 0 %}
{# The flat merge walks d3 first, then the lanes, then the heads.
   Keep the lane fixed for a whole d3 segment and handle wrap once per segment. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR15 {{ cr.rows }} ; DEC LR5 1 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
segment:
    SET LR1 {{ cr.in0_d3 }} ;;
dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ; DEC LR1 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR1 CR0 dot ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.in0_d2 }} next_head ;;
    SUB LR11 LR11 {{ cr.in0_d3 }} ; B segment_end ;;
next_head:
    SET LR3 CR0 ;;
segment_end:
    BNE LR10 CR0 segment ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR3 ; SET LR6 LR11 ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ; SET LR15 {{ cr.rows }} ; SET LR8 CR0 ;;
    SET LR14 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR11 LR6 ; SET LR3 LR8 ;;
    SET LR1 LR14 ; SET LR12 LR7 ;;
dot:
    LD.MULT R0 LR11 {{ cr.in0 }} ; DEC LR10 1 ;;
    {{ planes('LR3', dot=true) }}
    SET LR1 CR0 ; SUB LR11 LR11 {{ cr.headstep }} ; INC LR3 1 ;;
    INC LR12 1 ;;
    BEQ LR12 {{ cr.in0_d2 }} next_head ;;
    BNE LR3 LR13 next ;;
    SET LR3 CR0 ; INC LR11 1 ; B next ;;
next_head:
    SET LR3 CR0 ; SET LR12 CR0 ; ADD LR11 LR11 {{ cr.headstep }} ;;
    SUB LR11 LR11 {{ cr.pitch }} ;;
    INC LR11 1 ;;
next:
    BNE LR10 CR0 dot ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR6 LR11 ; SET LR8 LR3 ;;
    SET LR14 LR1 ; SET LR7 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
{% endif %}
