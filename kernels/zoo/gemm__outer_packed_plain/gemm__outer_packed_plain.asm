{# Input and output share the packed row order. #}
{% set width = (in0_d0 * 64 + 127) // 128 %}
{% set groups = (in0_d1 + 63) // 64 %}
{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.step }}{% endif %}{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR6 1 ;;
channel:
    SET LR8 CR0 ;;
tile:
    SUB LR2 LR8 {{ cr.step }} ; SET LR4 LR6 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR9 {{ cr.chunks_full }} ;;
{% if k >= 128 %}
chunk_loop:
    SET LR3 CR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; DEC LR3 1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.step }} ;;
lane_loop:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.full_last ~ ' lane_loop') }}
    {{ mac(false, ' ; DEC LR9 1 ; BNE LR9 CR1 chunk_loop') }}
{% endif %}
{% if k % 128 %}
    SET LR3 CR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; DEC LR3 1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.step }} ;;
{% if k % 128 > 1 %}
tail_loop:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.last_lane ~ ' tail_loop') }}
{% endif %}
    {{ mac(false) }}
{% endif %}
{% if width == 1 %}
{% if in0_d1 % 64 %}
    BEQ LR8 {{ cr.tiles_count }} store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if in0_d0 == 1 %}{{ cr.packed }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
{% if in0_d1 % 64 %}
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endif %}
stored:
{% else %}
{% if in0_d1 % 64 %}
{% set valid = in0_d0 * (in0_d1 % 64) %}
{% set partial_index = (groups - 1) * width + (valid - 1) // 128 %}
    SET LR10 CR0 ;;
{% if partial_index %}
    INC LR10 {{ partial_index }} ;;
{% endif %}
    BLT.S LR10 LR8 store_zero ;;
    BEQ LR10 LR8 store_partial ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if in0_d1 % 64 %}
    B stored ;;
store_partial:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B stored ;;
store_zero:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
stored:
{% endif %}
{% endif %}
    INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.tiles_count }} tile ;;
    SET LR6 LR4 ; INC LR7 1 ; BLT.S LR7 {{ cr.last_n }} channel ;;
    HALT ;;
