{% if out0_d2 % 128 == 0 and out0_d3 % 128 == 0 %}
{# Eight columns at a time. Pack eight rows with stride four into a 64-lane
   tile, then scatter eight lanes per multiply into the final column.
   Separating the four row residues avoids mixing them in the tile store. #}
{% macro indices() %}
    SET LR6 {{ cr.lane_bytes }} ; SET LR7 CR0 ;;
    ADDBI LRD6 4 ;;
    SET LR7 LR6 ;;
    SET LR6 {{ cr.lane_bytes }} ;;
{% endmacro %}
{% macro destinations(doubles) %}
    SET LR8 LR6 ; SET LR9 LR7 ;;
{% for i in range(doubles) %}
    ADD LR8 LR8 LR8 ; ADD LR9 LR9 LR9 ;;
{% endfor %}
{% endmacro %}
{% macro pack_group() %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR11 LR4 ;;
{% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if i < 7 %}; ADD LR11 LR11 LR14 ; LD.MULT R0 LR11 {{ cr.in0 }}{% else %}; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_in0 }}.L {{ cr.tile }} LR5 ; ADD LR4 LR4 {{ cr.input_step }}{% endif %}{% if i %}; ADDBI LRD8 1{% endif %} ;;
{% endfor %}
    ADDBI LRD8 -7 ;;
{% endmacro %}
    SET LR14 {{ cr.input_step }} ;;
    ADD LR14 LR14 LR14 ;;
    ADD LR14 LR14 LR14 ;;
tile_channel:
    SET LR2 LR1 ; SET LR13 CR0 ; SET LR12 {{ cr.columns }} ;;
tile_columns:
    SET LR3 LR2 ; SET LR15 CR0 ;;
    INC LR15 {{ out0_d2 // 128 }} ;;
tile_chunk:
    {{ indices() }}
    {{ destinations(3) }}
    ADDB LRD6 LR13 ; SET LR4 LR3 ; SUB LR5 LR0 CR1 ;;
tile_pack:
{% for residue in range(4) %}
    {{ pack_group() }}
{% endfor %}
{% for i in range(7) %}
    ADD LR4 LR4 LR14 {% if i == 6 %}; SET LR11 CR0{% endif %} ;;
{% endfor %}
    INC LR11 15 ;;
    BLT.S LR5 LR11 tile_pack ;;
    {{ indices() }}
    SET LR11 LR10 ; SET LR3 LR4 ; SET LR4 CR0 ;;
    INC LR4 128 ;;
{% for col in range(8) %}
    {# The source lane vector advances 8 each column. Reset the destination
       vector independently to [0,4,...,28] for the first row group. #}
    SET LR8 {{ cr.lane_bytes }} ; SET LR9 CR0 ;;
    ADDBI LRD8 4 ;;
    SET LR9 LR8 ;;
    SET LR8 {{ cr.lane_bytes }} ; SET LR5 CR0 ;;
    ADD LR8 LR8 LR8 ; ADD LR9 LR9 LR9 ; LD.MULT R0 LR5 {{ cr.tile }} ;;
    ADD LR8 LR8 LR8 ; ADD LR9 LR9 LR9 ;;
{% for row in range(16) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if row < 15 %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.tile }}{% else %}; LD.MULT R1 LR11 {{ cr.in1 }}{% endif %}{% if row %}; ADDBI LRD8 {{ 29 if row % 4 == 0 else 1 }}{% endif %} ;;
{% endfor %}
    MULT.VE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 {% if col < 7 %}; ADDBI LRD6 8{% endif %} ;;
    INC LR11 {{ out0_d2 // 128 }} ;;
{% endfor %}
    INC LR10 1 ; DEC LR15 1 ; SET LR4 CR0 ;;
    BNE LR15 CR0 tile_chunk ;;
    INC LR4 8 {% if out0_d2 > 128 %}; DEC LR11 {{ out0_d2 // 128 - 1 }}{% endif %} ;;
    INC.MODP2 LR13 LR4 7 ;;
    SET LR10 LR11 ; DEC LR12 8 ;;
    BNE LR13 CR0 tile_no_wrap ;;
    INC LR2 1 ;;
tile_no_wrap:
    BNE LR12 CR0 tile_columns ;;
    ADD LR1 LR1 {{ cr.channel_step }} ;;
    BLT.S LR1 {{ cr.channels }} tile_channel ;;
    HALT ;;
{% else %}
{# The producer's dimension-3 lanes must be gathered into dimension-2 output lanes. #}
{% macro gather(count, mask, label, n) %}
    SUB LR6 LR0 CR1 ; SET LR11 {{ count }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if n > 1 %}
{{ label }}:
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ; INC LR6 1 ; ADD LR5 LR5 {{ cr.input_step }} ; DEC LR11 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BGT.S LR11 LR12 {{ label }} ;;
{% endif %}
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.H ; INC LR6 1 ; ADD LR5 LR5 {{ cr.input_step }} ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR13 128 ; INC LR12 2 ;;
    SET LR14 LR13 {% if out0_d2 % 128 %}; INC LR15 {{ out0_d2 % 128 }}{% endif %} ;;
channel:
    SET LR3 LR2 ; SET LR7 CR0 ; SET LR10 CR0 ;;
column:
    SET LR5 LR3 ;;
{% if out0_d2 // 128 %}
    SET LR8 CR0 ; INC LR8 {{ out0_d2 // 128 }} ;;
full_chunk:
    {{ gather('LR14', 'CR15.L', 'gather_full', 128) }}
    DEC LR8 1 ; BGT.S LR8 CR1 full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ gather('LR15', cr.tail ~ '.L', 'gather_tail', out0_d2 % 128) }}
{% endif %}
    INC LR7 1 ; INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 no_wrap ;;
    INC LR3 1 ;;
no_wrap:
    BLT.S LR7 {{ cr.columns }} column ;;
    ADD LR2 LR2 {{ cr.channel_step }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
