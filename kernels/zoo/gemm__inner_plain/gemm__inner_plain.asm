    SET LR0 CR0 ; SET LR6 CR0 ; SET LR10 LR11 ;;
    DEC LR6 1 ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR1 CR0 ;;
batch:
    SET LR9 LR13 ; SET LR12 CR0 ;;
position:
    SET LR5 CR0 ; SET LR14 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR3 LR1 ; SET LR4 LR12 ;;
    SET LR7 {{ cr.lastk }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% if k % 128 == 0 %}
    SET LR7 CR0 ;;
chunk:
    SET LR4 CR0 ;;
    DEC LR4 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR3 1 ;;
lane_block:
{% for i in range(32) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 {% if loop.last %}; BLT.S LR4 {{ cr.chunks }}.H lane_block{% endif %} ;;
{% endfor %}
    INC LR7 1 ; BLT.S LR7 LR8 chunk ;;
    SET LR4 CR0 ; B dot_done ;;
{% else %}
{% macro lane(label, limit) %}
{{ label }}:
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; BLT.S LR4 {{ limit }} {{ label }} ;;
{% endmacro %}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
{% if k >= 128 %}
    SET LR7 LR8 ;;
    INC LR7 1 ;;
full_chunk_unaligned:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR4 CR0 ;;
    DEC LR4 1 ; INC LR3 1 ;;
    {{ lane('full_lane_unaligned', cr.chunks ~ '.H') }}
    DEC LR7 1 ; BNE LR7 CR1 full_chunk_unaligned ;;
{% endif %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR4 CR0 ; SET LR15 CR0 ;;
    DEC LR4 1 ; INC LR15 {{ k % 128 - 1 }} ;;
    {{ lane('tail_lane_unaligned', 'LR15') }}
{% endif %}
dot_done:
    INC LR6 1 ; DEC LR14 1 ; BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR1 LR1 {{ cr.rowstep }} ; SET LR12 CR0 ; DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
    SET LR12 CR0 ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
{# The repeat's heads select 64-lane halves of the linear output. #}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
    {{ number('LR9', n // out1_d3) }}
copy_group:
    SET LR1 LR2 ; SET LR5 LR4 ;;
    {{ number('LR6', out1_d2) }}
    ADD LR5 LR5 LR6 ; SET LR8 LR6 ;;
    ADD LR7 LR5 LR6 ;;
copy_row:
    LD.MULT.CYCLIC LR1 {{ cr.out0 }} LR0 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR1 2 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out1 }}.L {{ cr.out1 }} LR7 ; INC LR5 1 ; DEC LR8 1 ;;
    INC LR7 1 ; BNE LR8 CR0 copy_row ;;
    ADD LR4 LR4 LR6 ; DEC LR9 1 ;;
    ADD LR4 LR4 LR6 ;;
    BEQ LR9 CR0 copy_done ;;
    BEQ LR3 CR0 copy_high ;;
    SET LR3 CR0 ; INC LR2 1 ; B copy_group ;;
copy_high:
    INC LR3 64 ; B copy_group ;;
copy_done:
    HALT ;;
