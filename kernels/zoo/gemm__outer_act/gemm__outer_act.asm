{% if m == 1 %}
{% macro dot(lane, tag) %}
    SET LR2 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR7 {{ lane }} ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR2 1 ; INC LR6 1 ;;
{% if k > 128 %}
{{ tag }}_chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 LR14 {{ tag }}_chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
{% endmacro %}
{% macro store_group(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.height }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.height }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.height }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR14 1 ;;
    DEC LR4 1 ; INC LR9 {{ [0, n // 4 - 1] | max }} ;;
{% if n >= 4 %}
single_group:
{% for lane in range(4) %}{{ dot(lane, 'full' ~ lane) }}{% endfor %}
    {{ store_group(cr.pitch) }}
    INC LR8 1 ; BLT.S LR8 LR9 single_group ;;
{% endif %}
{% if n % 4 %}
{% for lane in range(n % 4) %}{{ dot(lane, 'tail' ~ lane) }}{% endfor %}
    {{ store_group(cr.group) }}
{% endif %}
    HALT ;;
{% else %}
{% macro segment(slot, start, count, dest, tag) %}
    SET LR2 LR10 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR2 {{ start * ((k + 127) // 128) }} ; INC LR7 {{ dest }} ; SET LR11 CR0 ;;
    INC LR11 {{ count - 1 }} ;;
{{ tag }}_pixel:
    SET LR4 LR15 ; SET LR6 CR0 ;;
{% if slot == 0 %}    DEC LR4 1 ;;
{% else %}    INC LR4 {{ slot * (3 * ((k + 127) // 128) + 3) - 1 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR6 1 ;;
{% if k > 128 %}
    SET LR3 LR2 ; INC LR3 1 ;;
{{ tag }}_chunk:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 LR14 {{ tag }}_chunk ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; AGG.SUM LR7 {{ cr.one }}.L ;;
    INC LR7 1 ; INC LR2 {{ (k + 127) // 128 }} ; INC LR12 1 ; BLT.S LR12 LR11 {{ tag }}_pixel ;;
{% endmacro %}
{% macro group(slots, prefix, partial) %}
{% for row in range(4) %}
{% for slot in range(slots) %}
{% set begin = [0, row * 128 - slot * in0_d3] | max %}
{% set end = [in0_d3, (row + 1) * 128 - slot * in0_d3] | min %}
{% if end > begin %}{{ segment(slot, begin, end - begin, slot * in0_d3 + begin - row * 128, prefix ~ row ~ 's' ~ slot) }}{% endif %}
{% endfor %}
{% set valid = [128, [0, slots * in0_d3 - row * 128] | max] | min %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full if valid == 128 else (cr.height if valid == 0 else (cr.group if partial else cr.pitch)) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; DEC LR14 1 ;;
spatial_y:
    SET LR15 CR0 ; SET LR8 CR0 ;;
{% if n >= 4 %}
spatial_group:
    {{ group(4, 'g', false) }}
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.chunks }} spatial_group ;;
{% endif %}
{% if n % 4 %}
    {{ group(n % 4, 't', true) }}
{% endif %}
    ADD LR10 LR10 LR1 ; INC LR9 1 ; BLT.S LR9 {{ cr.k_last }} spatial_y ;;
    HALT ;;
{% endif %}
