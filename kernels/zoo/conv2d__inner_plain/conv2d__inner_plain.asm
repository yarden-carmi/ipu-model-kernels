{% set w = in0_d3 %}
{% set pack = 128 // w %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set fast_gather = w == 32 and stride == 1 %}

{# Build a vertical window directly from NCHW rows. Only the current tile's
   windows are retained, to reuse them for every output filter. #}
{% macro gather(ky) %}
    SET LR6 LR3 ; SET LR7 LR1 ; SET LR12 CR0 ;;
{% if ky != 1 %}
    {{ 'INC' if ky == 2 else 'DEC' }} LR6 1 ; {{ 'INC' if ky == 2 else 'DEC' }} LR7 1 ;;
{% endif %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if w == 8 %}
    SET LR10 LR8 ; SET LR11 LR9 ;;
{% else %}
    SET LR11 LR13 ;;
{% if pack > 1 %}
    SET LR8 CR0 ;;
    INC LR8 5 ;;
{% endif %}
{% endif %}
gather_{{ ky }}:
    BLT.S LR7 CR0 skip_{{ ky }} ;;
    BGE.S LR7 {{ cr.in0_d2 }} skip_{{ ky }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
{% if w == 8 %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% else %}
{% if pack > 1 %}
    LD.MULT R0 LR8 {{ cr.masks }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% else %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% endif %}
{% endif %}
skip_{{ ky }}:
    INC LR6 {{ stride }} ; INC LR7 {{ stride }} ; INC LR12 1 ;;
{% if pack > 1 %}
    {{ 'ADDBI LRD10 8' if w == 8 else 'DEC LR11 ' ~ w ~ ' ; INC LR8 1' }} ; BLT.S LR12 {{ cr.last_ds }}.H gather_{{ ky }} ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR4 ;;
{% if w == 8 %}
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR14 ; SET LR6 LR14 ; SET LR7 CR0 ;;
    DEC LR6 2 ;;
{% for kx in range(3) %}
    LD.MULT R0 LR7 {{ cr.masks }} ; INC LR7 1 ;;
    MULT.RC.VV LR6 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR4 ;;
    INC LR4 1 ;;
{% endfor %}
{% else %}
    INC LR4 1 ;;
{% endif %}
{% endmacro %}

{# Unroll the four rows, loading the next partition mask in the current
   multiply word. Only the top and bottom taps can cross an image edge. #}
{% macro gather32(ky) %}
    SET LR6 LR3 ; SET LR11 LR13 ; SET LR8 LR12 ;;
{% if ky == 2 %}
    SET LR7 LR1 ;;
{% endif %}
{% if ky == 0 %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.masks }} ; INC LR8 1 ; DEC LR6 1 ; BLE.S LR1 CR0 g32_skip_top ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
g32_skip_top:
    LD.MULT R0 LR8 {{ cr.masks }} ; INC LR8 1 ;;
{% else %}
    LD.MULT R0 LR8 {{ cr.masks }} ; INC LR8 1 {% if ky == 2 %}; INC LR7 4 ; INC LR6 1{% endif %} ;;
{% endif %}
{% for j in range(1 if ky == 0 else 0, 4) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 {% if j != 0 %}; INC LR6 1 ; DEC LR11 32{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{{ '.FIRST' if j == 0 else '' }}{% if j != 3 %} ; LD.MULT R0 LR8 {{ cr.masks }} ; INC LR8 1{% endif %}{% if ky == 2 and j == 2 %} ; BGE.S LR7 {{ cr.in0_d2 }} g32_skip_bottom{% endif %} ;;
{% endfor %}
{% if ky == 2 %}
g32_skip_bottom:
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}

{% macro mac_panel(tag, limit, preloaded=false) %}
{% if not preloaded %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ;;
{% endif %}
    SET LR8 LR12 ; ADD LR9 LR13 LR12 ;;
{{ tag }}:
{% for ky in range(3) %}
{% for kx in range(3) %}
{% set idx = 'LR14' if w == 8 else ['LR10', 'LR14', 'LR11'][kx] %}
{% set mask = 'LR0' if w == 8 else ['LR3', 'LR0', 'LR12'][kx] %}
    MULT.RC.VE {{ idx }} LR8 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR8 1 ;;
    MULT.RC.VE {{ idx }} LR9 0 {{ mask }} {{ full }} {{ qi }} ; ACC.ADD ; INC LR9 1{% if w == 8 or kx == 2 %} ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR14 ; INC LR4 1{% endif %}{% if ky == 2 and kx == 2 %} ; BLT.S LR8 {{ limit }} {{ tag }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    SET LR6 CR0 ;;
    INC LR6 4 ;;
    LD.MULT.CYCLIC LR6 {{ cr.masks }} LR0 ;;
tile:
    SET LR3 LR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% if fast_gather %}
    SET LR12 CR0 ;;
    INC LR12 4 ;;
{% endif %}
{% if w == 8 %}
    SET LR8 LR15 ; SET LR9 LR15 ;;
    ADDBI LRD8 4 ;;
    SET LR8 LR15 ;;
{% endif %}
input_channel:
{% for ky in range(3) %}
    {{ gather32(ky) if fast_gather else gather(ky) }}
{% endfor %}
    ADD LR3 LR3 {{ cr.in0_d2 }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.in0_d1 }} input_channel ;;

    SET LR5 CR0 ; SET LR6 LR2 ; SET LR10 LR14 ;;
    SET LR11 LR14 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR10 1 ; INC LR11 1 ; INC LR3 1 ;;
    DEC LR12 1 ;;
    DEC LR5 1 ;;
output_channel:
    LD.MULT.CYCLIC LR0 {{ cr.masks }} LR14 ; SET LR4 CR0 ; SET LR8 LR13 ; SET LR9 LR14 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ; DEC LR8 1 ; DEC LR9 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    DEC LR4 1 ;;
    MULT.RC.VE LR14 LR9 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR14 ; INC LR4 1 ;;
{% if cin >= 14 %}
    SET LR7 CR0 ;;
full_panel:
    {{ mac_panel('full_mac', cr.full ~ '.H', true) }}
    INC LR7 1 ;;
    BGE.S LR7 {{ cr.full_panels }} full_done ;;
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; B full_panel ;;
full_done:
{% endif %}
{% if cin % 14 %}
    SET LR7 CR0 ;;
    INC LR7 {{ (cin % 14) * 9 - 1 }} ;;
    {{ mac_panel('tail_mac', 'LR7', cin < 14) }}
{% endif %}
{% if stride == 2 %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.patches }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 16 on off LR0 ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.last_ds }}.L {{ qo }} {{ cr.out0 }} LR6 ;;
{% else %}
{% if out0_d2 % pack %}
    SET LR7 LR2 ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} store_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.last_ds }}.L {{ qo }} {{ cr.out0 }} LR6 ; B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR6 ;;
stored:
{% endif %}
    ADD LR6 LR6 {{ cr.tiles }} ; BLT.S LR5 {{ cr.filter_last }} output_channel ;;
    INC LR1 {{ pack * stride }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.tiles }} tile ;;
    HALT ;;
