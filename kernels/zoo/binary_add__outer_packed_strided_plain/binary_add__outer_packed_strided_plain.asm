{# A packed group holds pixels 2g and 2g+1. For each adjacent pair
   of output blocks, walk groups at the patches view's spatial stride. #}
{% set c = in0_d1 %}
{% set chunks = (c + 127) // 128 %}
{% set group = (2 * c + 127) // 128 %}
{% set rem = c % 128 %}
{% set fast = chunks <= 2 and c % 16 == 0 %}
{% set piped = fast and chunks == 2 and out0_d1 > 1 %}
{% set tail = cr.tail ~ '.L' %}
{% macro begin_row(idx, ptr, mask, extra='') %}
    MULT.RC.VE {{ idx }} CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 {{ ptr }} {{ cr.in1 }} {{ extra }} ;;
{% endmacro %}
{% macro finish_row(ptr, mask, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR1 {{ ptr }} ; INC {{ ptr }} 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {{ extra }} ;;
{% endmacro %}
{% macro load_window(start) %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if start %}
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR12 ;;
{% endif %}
{% endmacro %}
{# Unaligned splits use bounded, eight-lane scatter runs. A short
   segment uses the trailing entries of the same byte ramp. #}
{% macro scatter(src, dst, n, load) %}
{% if n %}
{% set width = [n, 8] | min %}
{% set s = src + width - 8 %}
{% set d = dst + width - 8 %}
    SET LR8 LR14 ; SET LR9 LR15 {% if load %}; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %} ;;
    SET LR12 LR14 ; SET LR13 LR15 {% if load %}; INC LR7 1{% endif %} ;;
{% for i in range((n + 7) // 8) %}
{% set step = [8 * i, n - width] | min - ([8 * (i - 1), n - width] | min if i else 0) %}
{% if not i %}
{% if s %}    ADDBI LRD8 {{ s % 256 }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD12 {{ 8 - width }} {% if d %}; ADDBI LRD12 {{ d % 256 }}{% endif %} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD12 0 ; ADDBI LRD8 {{ step }} ; ADDBI LRD12 {{ step }} ;;
{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro generic_row(ptr, start, n, mask, extra='') %}
{% if start % 16 == 0 %}
    {{ load_window(start and n > 128 - start) }}
    {{ begin_row('LR10' if start else 'LR0', ptr, mask) }}
{% else %}
    {{ scatter(start, 0, [128 - start, n] | min, true) }}
    {{ scatter(0, 128 - start, [0, n - (128 - start)] | max, true) }}
    LD.MULT R0 {{ ptr }} {{ cr.in1 }} ;;
{% endif %}
    {{ finish_row(ptr, mask, extra) }}
{% endmacro %}
{% macro fast_pair(prefetch=false) %}
    {{ begin_row('LR0', 'LR4', 'CR15.L' if chunks > 1 else tail, '; SET LR7 LR2' if group > 2 else '') }}
    {{ finish_row('LR4', 'CR15.L' if chunks > 1 else tail, '; INC LR7 2 ; LD.MULT.CYCLIC LR7 ' ~ cr.in0 ~ ' LR12' if group > 2 else '') }}
{% if chunks > 1 %}
    {{ begin_row('LR11', 'LR4', tail) }}
    {{ finish_row('LR4', tail, '; INC LR7 1 ; LD.MULT.CYCLIC LR7 ' ~ cr.in0 ~ ' LR8' if group > 3 else '') }}
    {{ begin_row('LR10', 'LR5', 'CR15.L', '; ADD LR2 LR2 ' ~ cr.group_step if prefetch else '') }}
    {{ finish_row('LR5', 'CR15.L', '; LD.MULT.CYCLIC LR2 ' ~ cr.in0 ~ ' LR0' if prefetch else '') }}
{% endif %}
    {{ begin_row('LR13' if chunks > 1 else 'LR10', 'LR5', tail, '; SET LR7 LR2' if prefetch else '') }}
    {{ finish_row('LR5', tail, '; INC LR7 1 ; LD.MULT.CYCLIC LR7 ' ~ cr.in0 ~ ' LR11 ; BLT.S LR5 LR6 pair' if prefetch else '') }}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 {{ cr.block_rows }} ; SET LR12 CR0 ;;
    SET LR10 CR0 {% if fast %}; SET LR11 CR0{% else %}; INC LR12 128{% endif %} ;;
{% if fast %}
    INC LR11 128 ; INC LR10 {{ c if c < 256 else 128 }} ;;
{% if c == 256 %}
    INC LR10 128 ;;
{% endif %}
    ADD LR12 LR11 LR11 ; ADD LR13 LR10 LR11 ;;
{% if group > 3 %}
    ADD LR8 LR12 LR11 ;;
{% endif %}
{% elif rem %}
    INC LR10 {{ rem }} ;;
{% endif %}
block:
{% if piped %}
    ADD LR6 LR5 {{ cr.block_rows }} ; SET LR2 LR3 ;;
    DEC LR6 3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR7 LR2 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR11 ;;
pair:
    {{ fast_pair(true) }}
    {{ fast_pair() }}
{% else %}
    ADD {{ 'LR6' if fast else 'LR11' }} LR4 {{ cr.block_rows }} ; SET LR2 LR3 ;;
pair:
{% if fast %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR7 LR2 ;;
{% if group > 1 %}
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR11 ;;
{% endif %}
    {{ fast_pair() }}
{% else %}
    SET LR7 LR2 ; SET LR6 {{ cr.full_chunks }} ;;
{% if chunks > 1 %}
even_full:
    {{ generic_row('LR4', 0, 128, 'CR15.L', '; INC LR7 1') }}
    DEC LR6 1 ; BLT.S CR1 LR6 even_full ;;
{% endif %}
    {{ generic_row('LR4', 0, (c - 1) % 128 + 1, tail) }}
    ADD LR7 LR2 {{ cr.odd_base }} ; SET LR6 {{ cr.full_chunks }} ;;
{% if chunks > 1 %}
odd_full:
    {{ generic_row('LR5', rem, 128, 'CR15.L', '; INC LR7 1' if not rem else '') }}
{% if rem % 16 %}
    DEC LR7 1 ;;
{% endif %}
    DEC LR6 1 ; BLT.S CR1 LR6 odd_full ;;
{% endif %}
    {{ generic_row('LR5', rem, (c - 1) % 128 + 1, tail) }}
{% endif %}
    ADD LR2 LR2 {{ cr.group_step }} ; BLT.S LR4 {{ 'LR6' if fast else 'LR11' }} pair ;;
{% endif %}
    ADD LR4 LR4 {{ cr.block_rows }} ; ADD LR5 LR5 {{ cr.block_rows }} ; ADD LR3 LR3 {{ cr.group_rows }} ; BLT.S LR3 {{ cr.pair_last }} block ;;
    HALT ;;
