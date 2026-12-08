{% set w = in0_d3 %}
{% set pack = 128 // w %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}

{# A 32-wide tile contains four complete image rows. A cyclic window
   moves three rows together; only the exposed quarter needs a neighbor. #}
{% macro gather32(ky) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR13 {% if ky != 1 %}; SET LR11 LR13 ; SET LR8 CR0{% endif %} ;;
{% if ky == 1 %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% else %}
    {{ 'DEC' if ky == 0 else 'INC' }} LR11 32 ; INC LR8 {{ 6 if ky == 0 else 7 }} ; SET LR6 LR3 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} {{ 'LR0' if ky == 0 else 'LR14' }} ;;
    LD.MULT R0 LR8 {{ cr.masks }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; {{ 'DEC' if ky == 0 else 'INC' }} LR6 1 ; {{ 'DEC' if ky == 0 else 'INC' }} LR8 1 ;;
{% if ky == 0 %}
    BEQ LR1 CR0 gather32_done_{{ky}} ;;
{% else %}
    SET LR7 LR1 ;; INC LR7 4 ;;
    BGE.S LR7 {{ cr.in0_d2 }} gather32_done_{{ky}} ;;
{% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} {{ 'LR0' if ky == 0 else 'LR14' }} ;;
    LD.MULT R0 LR8 {{ cr.masks }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
gather32_done_{{ky}}:
{% endif %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.patches }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}

{# Build a vertical window directly from NCHW rows. Only the current tile's
   windows are retained, to reuse them for every output filter. #}
{% macro gather(ky) %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if w == 8 %}
    SET LR7 LR1 ; SET LR6 LR3 ; SET LR12 CR0 ;;
    SET LR8 LR15 ; SET LR9 LR15 ; SET LR10 LR15 ;;
    SET LR11 LR15 ; ADDBI LRD8 4 ;;
    ADDBI LRD10 4 ;;
    SET LR8 LR15 ; SET LR10 LR15 ;;
{% if ky == 0 %}
    DEC LR7 1 ; DEC LR6 1 ; ADDBI LRD8 120 ;;
{% elif ky == 2 %}
    INC LR7 1 ; ADDBI LRD8 8 ;;
{% endif %}
packed_loop_{{ky}}:
    BLT.S LR7 CR0 packed_next_{{ky}} ;;
    BGE.S LR7 {{ cr.in0_d2 }} packed_next_{{ky}} ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
packed_next_{{ky}}:
    INC LR7 1 ; INC LR12 1 ; ADDBI LRD8 8 ;;
    ADDBI LRD10 8 ;;
{% if ky != 1 %}
    SET LR14 CR0 ;; INC LR14 {{ 1 if ky == 0 else 15 }} ;;
    BLT.S LR12 LR14 packed_nowrap_{{ky}} ;;
    BGE.S LR14 LR12 packed_wrap_{{ky}} ;;
    B packed_nowrap_{{ky}} ;;
packed_wrap_{{ky}}:
    INC LR6 1 ; SET LR8 LR15 ; SET LR9 LR15 ;;
    ADDBI LRD8 4 ;; SET LR8 LR15 ;;
packed_nowrap_{{ky}}:
{% endif %}
    BLT.S LR12 {{ cr.last_ds }}.H packed_loop_{{ky}} ;;
{% if ky != 1 %}    SET LR14 CR0 ;; INC LR14 255 ;; INC LR14 1 ;;{% endif %}
{% else %}
{% for j in range(pack) %}
    SET LR7 LR1 ; SET LR6 LR3 ;;
{% if j + ky - 1 > 0 %}    INC LR7 {{ j + ky - 1 }} ;;{% elif j + ky - 1 < 0 %}    DEC LR7 1 ;;{% endif %}
{% if j + ky - 1 < 0 %}    DEC LR6 1 ;;{% elif j + ky - 1 >= pack %}    INC LR6 1 ;;{% endif %}
    BLT.S LR7 CR0 packed_skip_{{ky}}_{{j}} ;;
    BGE.S LR7 {{ cr.in0_d2 }} packed_skip_{{ky}}_{{j}} ;;
{% if w == 8 %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; SET LR8 LR15 ; SET LR9 LR15 ;;
    SET LR10 LR15 ; SET LR11 LR15 ;;
{% if (j + ky - 1) % pack %}    ADDBI LRD8 {{ ((j + ky - 1) % pack) * 8 }} ;;{% endif %}
{% if j %}    ADDBI LRD10 {{ j * 8 }} ;;{% endif %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 4 ; ADDBI LRD10 4 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% else %}
    SET LR11 LR13 ;;
{% set delta = (((j + ky - 1) % pack) - j) * w % 128 %}
{% if delta %}    INC LR11 {{ delta }} ;;{% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ;;
{% if delta %}    SET LR7 LR13 ;; DEC LR7 128 ;; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR7 ;; INC LR7 255 ;; INC LR7 1 ;; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR7 ;;{% endif %}
{% if pack > 1 %}    SET LR8 CR0 ;; INC LR8 {{ 5 + j }} ;; LD.MULT R0 LR8 {{ cr.masks }} ;; MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% else %}    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;{% endif %}
{% endif %}
packed_skip_{{ky}}_{{j}}:
{% endfor %}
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
{% else %}    INC LR4 1 ;;
{% endif %}
{% endmacro %}

{% macro mac_panel(tag, limit, preloaded=false) %}
{% if not preloaded %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ;;
{% endif %}
    SET LR8 CR0 ; SET LR9 LR13 ;;
    DEC LR8 1 ; DEC LR9 1 ;;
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
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% if w == 8 %}
    SET LR8 LR15 ; SET LR9 LR15 ;;
    ADDBI LRD8 4 ;;
    SET LR8 LR15 ;;
{% endif %}
input_channel:
{% for ky in range(3) %}
{% if w == 32 %}
    {{ gather32(ky) }}
{% else %}
    {{ gather(ky) }}
{% endif %}
{% endfor %}
{% set channel_rows = ((in0_d2 + 31) // 32) * 32 * w // 128 %}
{% for n in range(0, channel_rows, 255) %}    INC LR3 {{ [255, channel_rows-n] | min }} ;;{% endfor %}
    INC LR5 1 ;;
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
{% if out0_d2 % pack %}
    SET LR7 LR2 ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.tiles }} store_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.last_ds }}.L {{ qo }} {{ cr.out0 }} LR6 ; B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR6 ;;
stored:
    ADD LR6 LR6 {{ cr.tiles }} ; BLT.S LR5 {{ cr.filter_last }} output_channel ;;
    INC LR1 {{ pack }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.tiles }} tile ;;
    HALT ;;
