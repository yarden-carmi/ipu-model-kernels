{% set width = in0_d3 %}
{% set pitch = (width + 127) // 128 %}
{% set rows = (4 * width + 127) // 128 %}
{% macro segment(row, slot, channel, x, dest, first) %}
    SET LR3 LR10 ; SET LR2 CR0 ;;
    {% for _ in range(channel) %}ADD LR3 LR3 {{ cr.channel_step }} ;;{% endfor %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 {{ x // 128 }} ; INC LR2 {{ (x % 128 - dest) % 128 }} ; SET LR11 LR4 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR1 ; INC LR11 {{ (row * 4 + slot) * 3 }} ;;
    LD.MULT R0 LR11 {{ cr.c0 }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.c0 }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.c0 }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR11 LR5 ;;
    LD.MULT.CYCLIC LR11 {{ cr.c1 }} LR0 ; INC LR11 {{ (row * 4 + slot) * 3 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.c1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.c1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_both }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
{% endmacro %}
{% macro output_row(row) %}
    {% set ns = namespace(slot=0) %}
    {% for channel in range(4) %}
      {% set lo = [row * 128, channel * width] | max %}
      {% set hi = [(row + 1) * 128, (channel + 1) * width] | min %}
      {% if lo < hi %}
        {% set x = lo - channel * width %}
        {% set count = hi - lo %}
        {% set firstlen = [count, 128 - x % 128] | min %}
        {{ segment(row, ns.slot, channel, x, lo - row * 128, ns.slot == 0) }}
        {% set ns.slot = ns.slot + 1 %}
        {% if firstlen < count %}
          {{ segment(row, ns.slot, channel, x + firstlen, lo - row * 128 + firstlen, false) }}
          {% set ns.slot = ns.slot + 1 %}
        {% endif %}
      {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_both }}.{% if row == rows - 1 %}H{% else %}L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR14 CR0 ; DEC LR6 1 ;;
    INC LR14 {{ in0_d0 - 1 }} ;;
batch:
    SET LR8 CR0 ;;
spatial:
    SET LR7 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
group:
    {% for row in range(rows) %}{{ output_row(row) }}{% endfor %}
    INC LR4 {{ rows * 12 }} ; INC LR5 {{ rows * 12 }} ; INC LR7 1 ;;
    ADD LR10 LR10 {{ cr.group_step }} ; BLT.S LR7 {{ cr.groups }} group ;;
    SUB LR10 LR10 {{ cr.plane }} ;;
    INC LR10 {{ pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.height_end }} spatial ;;
    ADD LR12 LR12 {{ cr.plane }} ; SET LR10 LR12 ; INC LR9 1 ; BLT.S LR9 LR14 batch ;;
    HALT ;;
