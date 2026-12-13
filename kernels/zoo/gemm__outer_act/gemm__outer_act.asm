{# Split coefficients as in the original dot product, but reduce K lanes
   directly into the destination spatial lane. #}
{% set digits = 5 if k > 128 else 2 %}
{% macro coeff_load() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
{% macro bias_mac(acc, control='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ acc }} {{ control }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro rows(label, live, pixels, ds) %}
{% if live %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR7 {{ live }} ; INC LR12 {{ pixels - 1 }} ;;
{{ label }}:
    ADD LR4 LR15 {{ cr.bias_offset }} ; SET LR6 CR0 ;;
    {{ coeff_load() }} ;;
{% for d in range(digits) %}
    {{ bias_mac('ACC.ADD.FIRST' if loop.first else 'ACC.ADD', '' if loop.last else '; ' ~ coeff_load()) }}
{% endfor %}
{{ label }}_pixel:
    SET LR4 LR15 ; SET LR14 {{ cr.plane }} ;;
    DEC LR4 1 ;;
{{ label }}_chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ coeff_load() }} ;;
{% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; {% if loop.last %}DEC LR14 1 ; BNE LR14 CR1 {{ label }}_chunk{% else %}{{ coeff_load() }}{% endif %} ;;
{% endfor %}
    INC LR6 1 ; BLT.S LR6 LR12 {{ label }}_pixel ;;
    {{ store(ds) }}
    DEC LR7 1 ; BNE LR7 CR1 {{ label }} ;;
{% endif %}
{% endmacro %}
{% macro group(label, cols, ds) %}
{% set live = cols * out0_d2 %}
    {{ rows(label ~ '_full', live // 128, 128, cr.full) }}
    {{ rows(label ~ '_partial', 1 if live % 128 else 0, live % 128, ds) }}
{% set empty = 2 * ((out0_d2 + 63) // 64) - (live + 127) // 128 %}
{% if empty %}
    SET LR7 CR0 ;;
    INC LR7 {{ empty }} ;;
{{ label }}_padding:
    {{ store(cr.empty) }}
    DEC LR7 1 ; BNE LR7 CR1 {{ label }}_padding ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ;;
channel:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% if out0_d3 >= 4 %}
    SET LR9 {{ cr.groups }} ;;
spatial_group:
    {{ group('normal', 4, cr.normal_ds) }}
    DEC LR9 1 ; BNE LR9 CR1 spatial_group ;;
{% endif %}
{% if out0_d3 % 4 %}
    {{ group('tail', out0_d3 % 4, cr.tail_ds) }}
{% endif %}
    ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
