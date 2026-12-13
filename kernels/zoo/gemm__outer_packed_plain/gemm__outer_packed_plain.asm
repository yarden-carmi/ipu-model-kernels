{% if not bias and m == 1 and n >= 128 %}
{% set full = cr.full ~ '.L' %}
{% set spill_qf = cr.full ~ '.H' %}
{% set low_qf = cr.tail ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(first=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR4 {{ cr.minusone }} ; SET LR5 {{ cr.minusone }} ;;
    SET LR10 {{ cr.n }} ; SET LR11 CR0 ; SET LR8 CR1 ;;
    INC LR11 127 ;;
packed_tile:
    SET LR2 {{ cr.minusone }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% if k > 1 %}
    {{ product(true) }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BEQ LR2 LR12 packed_last ;;
packed_k:
    {{ product() }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; BLT.S LR2 LR12 packed_k ;;
packed_last:
{% endif %}
    {{ product(k == 1) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ spill_qf }} {{ cr.spill }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.spill }} ; SET LR3 {{ cr.minusone }} ; SET LR7 LR11 ; SET LR6 LR11 ;;
    {# Preserve the low part of the accumulator through the scatter. #}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ spill_qf }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ low_qf }} {{ cr.spill }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.spill }} ; BLT.S LR11 LR10 scatter ;;
    SUB LR6 LR10 CR1 ;;
scatter:
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ spill_qf }} ; ACC.ADD.FIRST ; INC LR3 1 ; DEC LR10 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ low_qf }} ; ACC.ADD ; INC LR7 1 ; INC LR5 1 ; DEC LR6 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BNE LR6 CR0 scatter ;;
    BNE LR10 CR0 packed_tile ;;
    HALT ;;
{% else %}
{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(count, label) %}
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
{% if count == 128 %}
{% for group in range(4) %}
{% for i in range(31) %}
    {{ mac(true) }}
{% endfor %}
{% if group < 3 %}
    {{ mac(true) }}
{% endif %}
{% endfor %}
    {{ mac(false, ' ; DEC LR7 1 ; BNE LR7 CR1 full_chunk') }}
{% elif count > 1 %}
{{ label }}_lane:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.last_tail ~ ' ' ~ label ~ '_lane') }}
    {{ mac(false) }}
{% else %}
    {{ mac(false) }}
{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.minusone }} ;;
    SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 CR0 ; SET LR9 {{ cr.width }} ;;
tile:
    SUB LR2 LR8 {{ cr.width }} ; SET LR4 LR6 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.chunks }} ;;
{% if k >= 128 %}
full_chunk:
    {{ chunk(128, 'full') }}
{% endif %}
{% if k % 128 %}
    {{ chunk(k % 128, 'partial') }}
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    {{ store(cr.full) }}
    INC LR8 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    HALT ;;
{% endif %}
