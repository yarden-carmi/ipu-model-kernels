{% set pitch = (in0_d2 + 127) // 128 %}
{% set chunks = (out0_d2 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% if padding == 0 and pitch == 1 %}
{# Pre-padded tiles: keep three consecutive columns in the cyclic ring.
   Each bias word loads the entering column of its sliding window. #}
{% set slots = ['LR0', 'LR8', 'LR12', 'LR15'] %}
{% macro tile_column(phase) %}
tile_{{ phase }}:
    LD.MULT R0 LR1 {{ cr.weights }} ; SET LR6 LR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} {{ slots[(phase + 2) % 4] }} ;;
    LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
    {% for x in range(3) %}
    {% for y in range(3) %}
    MULT.RC.VE LR9 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD
        {%- if y > 0 %} ; INC LR9 1
        {%- else %} ; SET LR9 {{ slots[(phase + x) % 4] }}
        {%- endif %}
        {%- if x < 2 or y < 2 %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }}
        {%- else %} ; INC LR3 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
            {%- if phase < 3 %} ; BGE.S LR2 {{ cr.center_end }} tile_next_channel
            {%- else %} ; BLT.S LR2 {{ cr.center_end }} tile_0
            {%- endif %}
        {%- endif %} ;;
    {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; DEC LR3 1 ;;
    INC LR8 128 ;;
    ADD LR12 LR8 LR8 ;;
    ADD LR15 LR12 LR8 ;;
tile_channel:
    SET LR2 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
{% for phase in range(4) %}{{ tile_column(phase) }}{% endfor %}
tile_next_channel:
    INC LR1 10 ; BLT.S LR1 {{ cr.last_weight }} tile_channel ;;
    HALT ;;
{% else %}

{# LR4 is the first valid input column of this window. Each tap reads
   the height vector directly; only a shift crossing a real seam loads
   the neighboring height vector. Independent coefficient rows keep
   each weight on its own quantization scale. #}
{% macro window(b, first, end, loop_label='') %}
    SET LR5 LR4 ; SET LR6 LR1 ; LD.MULT R0 LR1 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if first %}; INC LR6 {{ 3 * first }} {% endif %}; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    {% for x in range(first, end) %}
        {% if b > 0 or b + 1 < pitch %}
    SET LR7 LR5 ;;
    {{ 'DEC' if b > 0 else 'INC' }} LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} {{ 'LR0' if b > 0 else 'LR12' }} ;;
        {% endif %}
    LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
        {% for y in range(3) %}
            {% set dy = y - padding %}
            {% set mask = 'LR13' if dy == -1 and b == 0 else 'LR14' if dy == 1 and b + 1 == pitch and in0_d2 % 128 == 0 else 'LR0' %}
    MULT.RC.VE {{ ['LR9', 'LR8', 'LR10', 'LR15'][dy+1] }} LR0 0 {{ mask }} {{ full }} {{ q }} ; ACC.ADD
            {%- if not loop.last %} ; LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1
            {%- elif x + 1 < end %} ; INC LR5 {{ pitch }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8
            {%- else %} ; INC LR3 {{ chunks }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b + 1 == chunks else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
                {%- if loop_label %} ; INC LR2 1 ; INC LR4 {{ pitch }} ; BLT.S LR2 {{ cr.center_end }} {{ loop_label }}{% endif %}
            {%- endif %} ;;
        {% endfor %}
    {% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR1 ; SET LR14 CR0 ;;
    INC LR8 128 ; DEC LR14 1 ;;
    SET LR9 LR8 ; SET LR10 LR8 ; SET LR15 LR8 ;;
    DEC LR9 1 ; INC LR10 1 ; INC LR15 2 ;;
    ADD LR12 LR8 LR8 ;;
channel:
{% for b in range(chunks) %}
    SET LR3 LR11 ; SET LR4 CR0 ; SET LR2 CR0 ;;
    DEC LR3 {{ chunks - b }} {% if b %}; INC LR4 {{ b }}{% endif %} ;;
    {% if padding %}
    {{ window(b, 1, 3) }}
    {% endif %}
    {% if out0_d3 > 2 * padding %}
center_{{ b }}:
    {{ window(b, 0, 3, 'center_' ~ b) }}
    {% endif %}
    {% if padding %}
    {{ window(b, 0, 2) }}
    {% endif %}
{% endfor %}
    ADD LR11 LR11 {{ cr.out_plane }} ; INC LR1 10 ; BLT.S LR1 {{ cr.last_weight }} channel ;;
    HALT ;;
{% endif %}
