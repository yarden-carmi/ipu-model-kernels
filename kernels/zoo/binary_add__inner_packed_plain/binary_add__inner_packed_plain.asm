{% if in0_d3 <= 64 and in0_d2 <= 128 and in0_d2 % 2 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
batch_new:
    SET LR13 CR0 ; SET LR3 LR15 ;;
channel_new:
    SET LR5 CR0 ; SET LR2 CR0 ; SET LR11 LR3 ;;
column_new:
    SET LR6 LR1 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR9 LR2 ;;
    INC LR9 {{ in0_d3 }} ;;
pair_new:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 LR2 ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.masks }}.L ; LD.MULT R1 LR6 {{ cr.operand }} ; INC LR8 128 ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR7 {{ cr.masks }}.L ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.masks }}.L ; INC LR7 1 ; SET LR8 LR9 ;;
    INC LR8 128 ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR7 {{ cr.masks }}.L ; INC LR6 1 ; INC LR10 1 ;;
    INC LR7 1 ;;
    BLT.S LR10 {{ cr.pairs }} pair_new ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR2 1 ; INC LR5 1 ;;
    ADD LR11 LR11 {{ cr.channel_count }} ;;
    BLT.S LR5 {{ cr.width }} column_new ;;
    ADD LR1 LR1 {{ cr.plane_rows }} ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.channel_count }} channel_new ;;
    ADD LR15 LR15 LR4 ; INC LR14 1 ;;
    BLT.S LR14 LR12 batch_new ;;
    HALT ;;
{% elif in0_d3 in [32, 64] and in0_d2 <= 64 %}
{% macro segment(y, dest, tag='') %}
    SET LR7 LR1 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR7 {{ (y // 4) * ((4 * in0_d3 + 127) // 128) + ((y % 4) * in0_d3) // 128 }} ; INC LR2 {{ ((y % 4) * in0_d3) % 128 }} ; INC LR4 {{ dest * in0_d3 }} ;;
    SET LR3 LR2 ; SET LR6 CR0 {% if in0_d3 != 64 or y % 2 == 0 %}; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %} ;;
    INC LR3 128 ; INC LR6 {{ dest * in0_d3 + in0_d3 - 1 }} ;;
{% if in0_d3 != 64 or y % 2 == 0 %}
    LD.MULT R1 LR7 {{ cr.operand }} ;;
{% endif %}
segment_{{ tag }}{{ y }}:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.masks }}.L ;;
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR4 {{ cr.masks }}.L ;;
    INC LR2 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR6 segment_{{ tag }}{{ y }} ;;
{% endmacro %}
{% if in0_d3 == 64 and in0_d2 == 64 %}
{% macro group(phase, count, tag) %}
{% for row in range(8) %}
{% set n = [2, [count - row * 2, 0] | max] | min %}
{% if n > 0 %}
{% for slot in range(n) %}{{ segment(phase * 9 + row * 2 + slot, slot, tag) }}{% endfor %}
    SET LR8 LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n == 2 %}CR15.L{% else %}{{ cr.masks }}.H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ;;
{% else %}
    SET LR8 LR5 ;;
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR11 CR0 ;;
plane64:
    SET LR10 CR0 ; SET LR1 LR11 ; SET LR12 CR0 ;;
    INC LR12 7 ;;
groups64:
{% for phase in range(4) %}
    {{ group(phase, 9, 'p') }}
    INC LR10 1 ;;
    BEQ LR10 LR12 remainder64 ;;
{% endfor %}
    INC LR1 18 ; BLT.S LR10 LR12 groups64 ;;
remainder64:
    {{ group(3, 1, 'r') }}
    ADD LR11 LR11 {{ cr.plane_rows }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.planes }} plane64 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
plane:
{% for group in range((in0_d2 + 8) // 9) %}
{% for row in range(8) %}
{% set slots = 128 // in0_d3 %}
{% set count = [slots, [in0_d2 - group * 9 - row * slots, 9 - row * slots] | min] | min %}
{% if count > 0 %}
{% for slot in range(count) %}{{ segment(group * 9 + row * slots + slot, slot) }}{% endfor %}
    SET LR8 LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if count == slots %}CR15.L{% else %}{{ cr.masks }}.H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ;;
{% else %}
    SET LR8 LR5 ;;
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    ADD LR1 LR1 {{ cr.plane_rows }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 3) // 4) * ((4 * in0_d3 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR4 LR3 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.plane_rows }} same_plane ;;
    SET LR5 CR0 ; ADD LR3 LR3 {{ cr.plane_gap }} ;;
same_plane:
    BLT.S LR1 {{ cr.penultimate_row }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
{% endif %}
