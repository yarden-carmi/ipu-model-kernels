{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 {{ cr.ic }} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% macro zero_row() %}
    MULT.VE LR14 CR0 0 LR14 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
{% macro packed_group(count) %}
{% for row in range((9 * out0_d3 + 1023) // 1024 * 8) %}
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    {% for slot in range(count) %}
      {% set start = [row * 128, slot * out0_d3] | max %}
      {% set end = [(row + 1) * 128, (slot + 1) * out0_d3] | min %}
      {% if end > start %}
        SET LR6 LR1 ;;
        {% if slot %}INC LR6 {{ slot }} ;{% endif %} LD.MULT R0 LR6 {{ cr.in0 }} ;;
        {% for off in range(start, end, 8) %}
          {% set n = [8, end - off] | min %}
          {% set m = 8 - n %}
    SET LR8 LR4 ; SET LR9 LR5 ; SET LR10 LR4 ;;
    SET LR11 LR5 ; ADDBI LRD8 {{ off - slot * out0_d3 - m }} ;;
    ADDBI LRD10 {{ off - row * 128 - m }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD10 {{ m }} ;;
        {% endfor %}
      {% endif %}
    {% endfor %}
    {% if row * 128 >= count * out0_d3 %}{{ store(tail) }}{% elif (row + 1) * 128 >= count * out0_d3 %}{{ store((cr.packed_tail if count != 9 else cr.packed_full_tail) ~ '.L') }}{% else %}{{ store(full) }}{% endif %}
{% endfor %}
    INC LR1 {{ count }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;; DEC LR3 1 ;;
{% if const %}
    SET LR6 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
{% else %}
    LD.MULT.CYCLIC LR14 {{ cr.fp_lo }} LR14 ;;
{% endif %}
{% if out0_d3 <= 128 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
packed_plane:
{% if out0_d2 // 9 %}
    SET LR2 CR0 ;;
packed_group_loop:
    {{ packed_group(9) }}
    INC LR2 1 ; BLT.S LR2 {{ lr.fullgroupsm1 }} packed_group_loop ;;
{% endif %}
{% if out0_d2 % 9 %}{{ packed_group(out0_d2 % 9) }}{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ lr.planesm1 }} packed_plane ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR6 CR0 ;;
copy_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR1 1 ; INC LR2 1 ;;
    INC LR4 1 ; INC LR6 1 ; BEQ LR6 {{ lr.plane_input_rows }} next_plane ;;
    BNE LR4 {{ cr.group_rows }} copy_loop ;;
{% set padding = ((9 * out0_d3 + 1023) // 1024) * 8 - 9 * ((out0_d3 + 127) // 128) %}
{% if 0 <= padding <= 32 %}
    SET LR4 CR0 ;;
    {% for i in range(padding) %}{{ zero_row() }}{% endfor %}
{% else %}
    SET LR7 CR1 ; SET LR4 CR0 ; BEQ {{ cr.group_pad_rows }} CR0 copy_loop ;;
group_padding:
    MULT.VE LR14 CR0 0 LR14 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.group_pad_rows }} group_padding ;;
{% endif %}
    B copy_loop ;;
next_plane:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ; BEQ {{ lr.plane_pad_rows }} CR0 plane_done ;;
plane_padding:
    MULT.VE LR14 CR0 0 LR14 {{ tail }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; BLT.S LR7 {{ lr.plane_pad_last }} plane_padding ;;
plane_done:
    BLT.S LR2 {{ lr.total_rows }} copy_loop ;;
    HALT ;;
{% endif %}
