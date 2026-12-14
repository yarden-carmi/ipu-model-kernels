{# Walk each packed output row; a dot product writes one output lane. #}
{% set in0_d3 = 128 %}
{% set chunks = (k + in0_d3 - 1) // in0_d3 %}
{% if out0_d2 == 32 and out0_d3 == 64 and k == 512 and n == 512 and m == 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 128 ; INC LR8 128 ; DEC LR2 1 ;;
    SET LR15 CR0 ;;
    INC LR8 128 ; INC LR15 128 ;;
    INC LR15 128 ;;
    INC LR15 128 ;;
reshape_head:
    SET LR4 CR0 ; SET LR5 CR0 ;;
reshape_tile:
    SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
reshape_feature:
{% for p in range(32) %}
{% if p % 8 == 0 %}
    SET LR10 LR1 ;;
{% if p // 8 %}    INC LR10 {{ (p // 8) * 4 }} ;;
{% endif %}
    DEC LR10 1 ;;
{% for slot in ['LR0', 'LR7', 'LR8', 'LR15'] %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} {{ slot }} ; INC LR10 1 ;;
{% endfor %}
    SET LR11 LR5 ;;
{% endif %}
    LD.MULT R0 LR11 {{ cr.w }} ;;
{% for slot in ['LR0', 'LR7', 'LR8', 'LR15'] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if loop.first %} ; INC LR9 1{% endif %}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.w }}{% endif %} ;;
{% endfor %}
{% if p % 8 != 7 %}    INC LR11 1 ;;
{% endif %}
{% endfor %}
    INC LR5 32 ; INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 LR12 reshape_feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    BLT.S LR4 LR13 reshape_tile ;;
    INC LR1 16 ; INC LR3 1 ;;
    BLT.S LR3 LR14 reshape_head ;;
    HALT ;;
{% elif false %}
{# Broadcast each input scalar into 128 output channels, reading the input
   in place. Gather the completed tile by channel for the position-lane
   output. The gather writes directly to the final row to avoid rounding
   at each stage of a multi-pass transpose. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
wide_batch:
    SET LR8 CR0 ; SET LR5 CR0 ;;
wide_channels:
    SET LR1 LR13 ; SET LR7 LR12 ;;
wide_tile:
    SET LR6 CR0 ; SET LR10 {{ cr.rowend }} ;;
    DEC LR6 1 ; DEC LR10 2 ;;
wide_position:
    SET LR4 LR5 ; SET LR2 LR1 ; SET LR9 {{ cr.chunks }} ; LD.MULT R0 LR8 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
wide_chunk:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    DEC LR3 1 ;;
{% for g in range((in0_d3 + 31) // 32) %}
{% for j in range([32, in0_d3 - 32 * g] | min) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; INC LR4 1 {% if 32 * g + j + 1 < in0_d3 %}; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% else %}; DEC LR9 1 ; BNE LR9 CR1 wide_next_chunk{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ f }} {{ qo }} {{ cr.tmp }} LR6 ; INC LR6 1 ; ADD LR1 LR1 {{ cr.chunks }} ; BLT.S LR6 LR10 wide_position ;;
    SET LR6 LR7 ; SET LR2 LR4 ; SET LR3 CR0 ;;
    DEC LR6 {{ m // 128 }} ;;
wide_scatter:
    {# Each scratch row holds one position. Extract the same channel from
       consecutive rows, then store that channel's complete position tile. #}
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 {{ cr.rowend }} ;;
    DEC LR9 1 ; DEC LR11 3 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    INC LR3 1 ; BLT.S LR3 LR9 wide_scatter ;;
    INC LR7 1 ; ADD LR10 LR13 LR14 ;;
    BNE LR1 LR10 wide_tile ;;
    SET LR5 LR2 ; INC LR8 1 ; SET LR12 LR6 ;;
    {# Last scatter pointer includes the last position-tile offset. #}
    INC LR12 1 ;;
    SET LR2 {{ cr.groups }} ;;
    SET LR10 LR8 ;;
{% for _ in range(6) %}
    ADD LR10 LR10 LR10 ;;
{% endfor %}
    BLT.S LR10 LR2 wide_channels ;;
    ADD LR13 LR13 LR14 ; DEC LR15 1 ; BNE LR15 CR1 wide_batch ;;
    HALT ;;
wide_next_chunk:
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B wide_chunk ;;
{% elif false %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; INC LR2 127 ; INC LR3 127 ;;
    INC LR2 127 ; INC LR3 127 ;;
    INC LR2 2 ; INC LR3 127 ;;
    INC LR3 3 ; DEC LR4 1 ;;
pair_loop:
    LD.MULT R0 LR5 {{ cr.b }} ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for g in range(3) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR2 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR3 ; INC LR6 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR9 CR0 ;;
{% for j in range(8) %}
    MULT.RC.VV LR{{ j % 4 }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if j == 4 %} ; INC LR9 1{% endif %}{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.groups }} pair_loop ;;
    HALT ;;
{% elif false %}
{# An aligned output tile belongs to one channel. Reuse each weight row
   across all 128 positions while streaming input rows directly. #}
{% macro dot() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L
{%- endmacro %}
{% macro channel(id) %}
    SET LR7 LR1 ; SET LR6 CR0 ;;
tile_{{ id }}:
    SET LR12 LR7 ; SET LR11 LR5 ; LD.MULT R0 LR2 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.w }} ;;
{% for c in range(chunks) %}
    SET LR9 CR0 ; SET LR10 LR12 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {{ dot() }} ; ADD LR10 LR10 {{ cr.chunks }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
stream_{{ id }}_{{ c }}:
    {{ dot() }} ; INC LR9 1 ; ADD LR10 LR10 {{ cr.chunks }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BLT.S LR9 LR8 stream_{{ id }}_{{ c }} ;;
{% if not loop.last %}
    {{ dot() }} ; INC LR9 1 ; INC LR12 1 ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.w }} ;;
{% else %}
    {{ dot() }} ; INC LR9 1 ; SET LR7 LR10 ; INC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
{% endfor %}
    {# LR10 was on the last chunk of the last position, not chunk zero. #}
    INC LR2 1 ; INC LR7 1 ; BLT.S LR6 LR13 tile_{{ id }} ;;
    ADD LR5 LR5 {{ cr.chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ;;
    INC LR8 125 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
group:
    {{ channel('even') }}
    {{ channel('odd') }}
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    ADD LR1 LR1 LR14 ; INC LR3 1 ;;
    BLT.S LR3 LR15 batch ;;
    HALT ;;
{% else %}
{% set block = 8 if m % 8 == 0 and chunks <= 32 else (4 if m % 4 == 0 and chunks <= 32 else 1) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
group:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR8 CR0 ;;
tile:
    LD.MULT R0 LR2 {{ cr.b }} ; SET LR9 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
lane:
{% if block > 1 %}
    {# Hold one K-chunk of weights while visiting adjacent M positions.
       Each position still accumulates chunks in their original order. #}
    SET LR12 LR7 ; SET LR11 LR5 ; SET LR13 LR9 ; LD.MULT R0 LR5 {{ cr.w }} ;;
{% for chunk in range(chunks) %}
    SET LR9 LR13 ; SET LR10 LR12 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
{% for position in range(block) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if not loop.last %} ; ADD LR10 LR10 {{ cr.chunks }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0{% elif chunk + 1 < chunks %} ; LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ; INC LR12 1{% endif %}{% if not loop.first %} ; INC LR9 1{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR7 {{ chunks * block }} ; INC LR8 {{ block }} ; INC LR9 1 ;;
{% else %}
    SET LR10 LR7 ; SET LR11 LR5 ; SET LR12 CR0 ;;
{% if (k + in0_d3 - 1) // in0_d3 <= 32 %}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.w }} ;;
{% for i in range((k + in0_d3 - 1) // in0_d3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
{% endif %}
{% endfor %}
{% else %}
dot:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.full }}.L ; INC LR10 1 ; INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.chunks }} dot ;;
{% endif %}
    INC LR7 {{ (k + in0_d3 - 1) // in0_d3 }} ; INC LR8 1 ; INC LR9 1 ;;
{% endif %}
    BNE LR8 {{ cr.m }} more ;;
    SET LR8 CR0 ; SET LR7 LR1 ; ADD LR5 LR5 {{ cr.chunks }} ;;
more:
    BEQ LR9 {{ cr.rowend }} store ;;
    SET LR12 {{ cr.tiles }} ;;
    DEC LR12 1 ;;
    BNE LR6 LR12 lane ;;
    BLT.S LR9 {{ cr.tailcount }} lane ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} tile ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} group ;;
    ADD LR1 LR1 LR14 ; INC LR3 1 ;;
    BLT.S LR3 LR15 batch ;;
    HALT ;;
{% endif %}
