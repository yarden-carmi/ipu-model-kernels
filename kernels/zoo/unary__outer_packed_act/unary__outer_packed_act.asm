{% set p = [1, 128 // in0_d1]|max %}
{% macro lanes(first, count) %}
    SET LR11 LR4 ;;
{% for i in range((first * in0_d1 + 254) // 255) %}
    INC LR11 {{ [255, first * in0_d1 - i * 255]|min }} ;;
{% endfor %}
{% if count > 1 %}
    SET LR13 LR11 ;;
{% endif %}
{% for slab in range((count + 31) // 32) %}
{% for k in range([32, count - slab * 32]|min) %}
{% set pos = slab * 32 + k %}
    MULT.EE {{ 'LR11' if pos % 2 == 0 else 'LR13' }} CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 {% if pos + 1 < count %}; INC {{ 'LR13' if pos % 2 == 0 else 'LR11' }} {{ in0_d1 if pos == 0 else 2 * in0_d1 }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
{% macro segment(start, n, tag) %}
{% set first = start % p %}
{% set prefix = [n, (p - first) % p]|min %}
{% set remain = n - prefix %}
{% if prefix %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ lanes(first, prefix) }}
{% if first + prefix == p %}
    ADD LR1 LR1 {{ cr.pixel_stride }} ;;
{% endif %}
{% endif %}
{% if remain // p %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
{% for i in range(((remain // p - 1) + 254) // 255) %}
    INC LR12 {{ [255, remain // p - 1 - i * 255]|min }} ;;
{% endfor %}
gather_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ lanes(0, p) }}
    ADD LR1 LR1 {{ cr.pixel_stride }} ; INC LR7 1 ; BLT.S LR7 LR12 gather_{{ tag }} ;;
{% endif %}
{% if remain % p %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ lanes(0, remain % p) }}
{% endif %}
{% if start + n == out0_d3 and out0_d3 % p %}
    ADD LR1 LR1 {{ cr.pixel_stride }} ;;
{% endif %}
{% endmacro %}
{% macro group(rows, tag) %}
{% for b in range((2 * out0_d3 + 127) // 128) %}
{% set begin = b * 128 %}
{% set end = [begin + 128, rows * out0_d3]|min %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for r in range(rows) %}
{% set lo = [begin, r * out0_d3]|max %}
{% set hi = [end, (r + 1) * out0_d3]|min %}
{% if hi > lo %}
    {{ segment(lo - r * out0_d3, hi - lo, tag ~ '_' ~ b ~ '_' ~ r) }}
{% endif %}
{% endfor %}
{% if end <= begin %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ (cr.odd_tail if rows == 1 else cr.out_tail) if end > begin and end - begin < 128 else cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
channel:
    ADD LR1 LR9 LR10 ; SET LR6 CR0 ; SET LR14 CR0 ;;
{% for i in range(((out0_d2 // 2 - 1) + 254) // 255) %}
    INC LR14 {{ [255, out0_d2 // 2 - 1 - i * 255]|min }} ;;
{% endfor %}
{% if out0_d2 // 2 %}
group_loop:
    {{ group(2, 'normal') }}
    INC LR6 1 ; BLT.S LR6 LR14 group_loop ;;
{% endif %}
{% if out0_d2 % 2 %}
    {{ group(1, 'odd') }}
{% endif %}
    INC LR3 1 ; INC LR4 1 ;;
    BNE LR4 {{ cr.lane_count }} nowrap ;;
    SET LR4 CR0 ; INC LR10 1 ;;
nowrap:
    BLT.S LR3 {{ cr.channels }} channel ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ;;
    INC LR8 1 ; BLT.S LR8 {{ cr.batch_end }} batch ;;
    HALT ;;
