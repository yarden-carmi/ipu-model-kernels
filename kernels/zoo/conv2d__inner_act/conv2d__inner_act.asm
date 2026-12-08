{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.width ~ '.L' %}
{# Alternate input slots so the next channel's row loads while the current
   one is still in use. The right tap frees each coefficient register on its
   last use, letting the same word load the next channel's coefficients. #}
{% macro row_taps(slot, more, fast, back='') %}
{% set left, center, right, next = ['LR2','LR0','LR1','LR4'] if slot == 0 else ['LR3','LR4','LR5','LR0'] %}
    MULT.RC.VE {{ left }} LR10 0 LR1 {{ ds }} {{ qi }} ; ACC.ADD {% if more %}; ADD LR9 LR9 {{ cr.height }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} {{ next }}{% endif %} ;;
    MULT.RC.VE {{ left }} LR11 0 LR1 {{ ds }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE {{ center }} LR12 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% if not fast %}
    MULT.RC.VE {{ center }} LR13 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% endif %}
    MULT.RC.VV {{ right }} R0 0 LR2 {{ ds }} {{ qi }} ; ACC.ADD {% if more %}; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }}{% endif %} ;;
    MULT.RC.VV {{ right }} R1 0 LR2 {{ ds }} {{ qi }} ; ACC.ADD {% if more %}; INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }}{% endif %}{% if back %}; BLT.S LR9 LR14 {{ back }}{% endif %} ;;
{% endmacro %}

{% macro vertical(ky, fast) %}
{% set tag = ky|string ~ ('_fast' if fast else '_full') %}
    SET LR9 LR6 {% if ky == 0 %}; BEQ LR6 CR0 skip_{{ tag }}{% elif ky == 2 %}; BEQ LR6 {{ cr.height }}.H skip_{{ tag }}{% endif %} ;;
{% if ky != 1 %}    {{ 'DEC' if ky == 0 else 'INC' }} LR9 1 ;;{% endif %}
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.weights }} ; ADD LR14 LR9 {{ cr.last_pair }} ;;
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% if cin > 2 %}
pair_{{ tag }}:
    {{ row_taps(0, true, fast) }}
    {{ row_taps(1, true, fast, 'pair_' ~ tag) }}
{% endif %}
    {{ row_taps(0, cin % 2 == 0, fast) }}
{% if cin % 2 == 0 %}{{ row_taps(1, false, fast) }}{% endif %}
{% if ky != 1 %}
    B end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR8 LR8 {{ cr.plane_rows }} ;;
end_{{ tag }}:
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 127 ; INC LR4 128 ; SET LR5 CR0 ;;
    INC LR5 129 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR10 126 ; INC LR11 254 ; INC LR12 127 ;;
    SET LR13 LR11 ; DEC LR8 1 ;;
    INC LR13 1 ; BEQ {{ qi }} {{ cr.width }}.H select_fast ;;
{% for fast in [false, true] %}
{% set path = 'fast' if fast else 'full' %}
{% if fast %}
select_fast:
    ADD LR8 LR8 {{ cr.table_rows }} ;;
{% endif %}
{{ path }}_entry:
    SET LR6 CR0 ;;
{{ path }}_row:
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% for ky in range(3) %}{{ vertical(ky, fast) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR6 1 ;;
    INC LR7 1 ; BGE.S LR7 {{ cr.output_last }} done_{{ path }} ;;
    BGE.S LR6 {{ cr.height }}.L {{ path }}_entry ;;
    SUB LR8 LR8 {{ cr.channel_rows }} ; B {{ path }}_row ;;
done_{{ path }}:
    HALT ;;
{% endfor %}
