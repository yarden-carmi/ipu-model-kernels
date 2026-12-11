{% set pitch = (in0_d2 + 127) // 128 %}
{% set chunks = (out0_d2 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}

{% if cin == 1 and groups == 1 and kh == 3 and kw == 3 and stride == 1 and padding == 0 and pitch == 1 and chunks == 1 and in0_d2 == out0_d2 + 2 and in0_d3 == out0_d3 + 2 %}
{# The tile already includes its halo. Rotate the three-column window in
   four cyclic slots, loading only the entering column on each iteration.
   At most 126 lanes are stored, so shifts of 0..2 stay in the source row
   for every stored lane, including in the slot at the end of the ring. #}
{% set slots = ['LR0', 'LR12', 'LR13', 'LR14'] %}
{% set lanes = cr.tail ~ '.L' %}
{% macro tile_column(phase) %}
tile_column_{{ phase }}:
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR6 LR1 ; SET LR7 CR0 ; SET LR9 LR12 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} {{ slots[(phase + 2) % 4] }} ; INC LR5 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ lanes }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    MULT.EE LR12 CR1 0 LR0 {{ lanes }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ; SET LR8 {{ slots[phase] }} ;;
    {% for x in range(3) %}
    {% for y in range(3) %}
    MULT.RC.VE LR8 LR7 0 LR0 {{ lanes }} {{ q }} ; ACC.ADD
    {%- if y > 0 %} ; INC LR8 1 ; INC LR7 3 ; INC LR9 3
    {%- elif x > 0 %} ; SET LR8 {{ slots[(phase + x) % 4] }} ; DEC LR7 5 ; DEC LR9 5
    {%- else %} ; INC LR6 1 ; LD.MULT R1 LR6 {{ cr.weights }}
    {%- endif %} ;;
    MULT.RC.VE LR8 LR9 0 LR0 {{ lanes }} {{ q }} ; ACC.ADD
    {%- if y == 2 and x == 2 %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ lanes }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1
        {%- if phase < 3 %} ; BGE.S LR2 LR10 tile_next_channel{% else %} ; BLT.S LR2 LR10 tile_column_0{% endif %}
    {%- endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ; SET LR10 {{ cr.width }} ; DEC LR3 1 ;;
    INC LR12 128 ; DEC LR10 3 ;;
    ADD LR13 LR12 LR12 ;;
    ADD LR14 LR13 LR12 ;;
tile_channel:
    SET LR2 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ; INC LR5 1 ;;
    {% for phase in range(4) %}{{ tile_column(phase) }}{% endfor %}
tile_next_channel:
    ADD LR1 LR1 {{ cr.weight_step }} ;;
    BLT.S LR1 {{ cr.weights_end }} tile_channel ;;
    HALT ;;
{% else %}
{% macro chunk(b) %}
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR4 LR12 ; SET LR6 LR1 ;;
    SET LR11 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
ci_{{ b }}:
    LD.MULT R0 LR6 {{ cr.weights }} ;;
    INC LR6 1 ; LD.MULT R1 LR6 {{ cr.weights }} ;;
    INC LR6 1 ;;
    {% for x in range(kw) %}
    SET LR5 LR2 ;;
    {% if x > padding %}INC LR5 {{ x-padding }} ;;{% elif x < padding %}DEC LR5 {{ padding-x }} ;;{% endif %}
    {% if padding %}
    BLT.S LR5 CR0 skip_{{ b }}_{{ x }} ;;
    BGE.S LR5 {{ cr.width }} skip_{{ b }}_{{ x }} ;;
    {% endif %}
    {% if pitch == 2 %}ADD LR5 LR5 LR5 ;;{% endif %}
    ADD LR5 LR5 LR4 {% if b %}; INC LR5 {{ b }}{% endif %} ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% if b > 0 %}
    DEC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {% endif %}
    {% if b + 1 < pitch %}
    INC LR5 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    INC LR8 128 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% endif %}
    {% if cin == 1 and groups == 1 and kh == 3 and kw == 3 and stride == 1 and padding == 0 and pitch == 1 and chunks == 1 %}
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 {% if x %}; INC LR7 {{ x }}{% endif %} ;;
    {% for y in range(3) %}
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ; INC LR7 128 ;;
    {% if not loop.last %}INC LR8 1 ; DEC LR7 125 ;;{% endif %}
    {% endfor %}
    {% else %}
    {% for y in range(kh) %}
    {% set shift = y - padding %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    INC LR8 {{ 128 + shift }} {% if y*kw+x %}; INC LR7 {{ y*kw+x }}{% endif %} ;;
    {% if b == 0 and shift < 0 %}INC LR9 {{ -shift }} ;;{% elif b + 1 == pitch and shift > 0 %}DEC LR9 {{ shift }} ;;{% endif %}
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR8 LR7 0 LR9 {{ ds }} {{ q }} ; ACC.ADD ; INC LR7 128 ;;
    {% endfor %}
    {% endif %}
skip_{{ b }}_{{ x }}:
    {% endfor %}
    ADD LR4 LR4 {{ cr.plane }} ; INC LR11 1 ; BLT.S LR11 {{ cr.channels }} ci_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == chunks-1 else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR13 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR2 CR0 ;;
column:
    {% for b in range(chunks) %}{{ chunk(b) }}{% endfor %}
    SET LR10 CR0 ;;
    INC LR10 {{ out0_d3 - 1 }} ;;
    INC LR2 1 ; BLT.S LR2 LR10 column ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.out_group }} same_group ;;
    SET LR13 CR0 ; ADD LR12 LR12 {{ cr.group_plane }} ;;
same_group:
    BLT.S LR1 {{ cr.weights_end }} channel ;;
    HALT ;;
{% endif %}
