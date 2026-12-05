# Transpose a 128x128 RHS tile by seven stable parity splits. Each split
# halves the column span and concatenates two adjacent K groups.
{% macro split(i, input, output, base, raw) %}
    SET LR7 {{ input }} ; SET LR8 {{ output }} ; SET LR10 CR0 ;;
    SET LR9 LR8 ; INC LR10 63 ;;
    INC LR9 63 ; LD.MULT R0 LR7 {{ base }} ;;
split_{{ i }}:
    {{ split_pair(base, raw, true) }} ; BGT.S LR10 CR1 split_{{ i }} ;;
    {{ split_pair(base, raw, false) }} ;;
{% endmacro %}

{% macro split_pair(base, raw, prefetch) %}
    {% if raw %}ADD LR7 LR7 {{ cr.brows }}{% else %}INC LR7 1{% endif %} ;
    LD.MULT R1 LR7 {{ base }} ; MULT.VE LR15 CR1 0 LR15 {{ cr.control }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 on off LR15 ;;
    MULT.VE LR11 CR1 0 LR15 {{ cr.control }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 on off LR12 ;
    ACTIVATE.QUANTIZE identity {{ cr.control }}.L {{ cr.qf_in1 }}.L {{ cr.panel }} LR8 ;;
    MULT.VE LR15 CR1 0 LR15 {{ cr.control }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 on_inv off LR15 ;
    INC LR8 1 ; INC LR9 1 ; {% if raw %}ADD LR7 LR7 {{ cr.brows }}{% else %}INC LR7 1{% endif %}
    {% if prefetch %}; LD.MULT R0 LR7 {{ base }}{% endif %} ;;
    MULT.VE LR11 CR1 0 LR15 {{ cr.control }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 on_inv off LR12 ;
    ACTIVATE.QUANTIZE identity {{ cr.control }}.L {{ cr.qf_in1 }}.L {{ cr.panel }} LR9 ;
    DEC LR10 1
{% endmacro %}

    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
batch:
    SET LR4 {{ cr.counts }}.L ;;
head_pair:
    SET LR5 CR0 ; SET LR6 LR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR12 CR0 ;;
    INC LR12 2 ;;
transpose_chunk:
    {{ split(0, 'LR6', cr.k, cr.vbase, true) }}
    SET LR6 LR7 ; SET LR13 {{ cr.k }} ;;
    INC LR13 128 ;;
    {% for i in range(1, 7) %}
    {{ split(i, cr.k if i % 2 else 'LR13', 'LR5' if i == 6 else ('LR13' if i % 2 else cr.k), cr.panel, false) }}
    {% endfor %}
    INC LR5 128 ; BLT.S LR5 {{ cr.last_tile }} transpose_chunk ;;

    SET LR6 CR0 ; SET LR12 CR0 ;;
head:
    SET LR5 {{ cr.counts }}.H ;;
query_pair:
    SET LR7 LR1 ; ADD LR8 LR1 {{ cr.krows }}.L ; SET LR13 {{ cr.krows }}.L ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ;;
    SET LR10 CR0 ; SET LR9 LR6 ; INC LR15 128 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
    ADD LR14 LR6 LR15 ; DEC LR10 1 ; SET LR11 {{ cr.krows }}.H ; LD.MULT R0 LR9 {{ cr.panel }} ; BEQ LR13 CR1 single_col ;;

{% macro dot(which, first) %}
    {% if which == 0 %}DEC LR15 128{% else %}INC LR15 128{% endif %} ;
    MULT.RC.VV LR15 R0 0 LR12 {{ cr.control }}.L {{ cr.qf_in0 }}.L ;
    AGG.SUM{{ '.FIRST' if first else '' }} LR{{ 10 + which }} {{ cr.control }}.L ; INC LR{{ 10 + which }} 1
{% endmacro %}

{% macro dots(tag, first, last) %}
    {% if not first %}
{{ tag }}_chunk:
    SET LR10 CR0 ; SET LR11 {{ cr.krows }}.H ; INC LR14 128 ;;
    DEC LR10 1 ; INC LR7 1 ; INC LR8 1 ;;
    {% endif %}
{{ tag }}_col:
    {{ dot(0, first) }} ;;
    {{ dot(1, first) }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.panel }} ; BLT.S LR10 {{ cr.control }}.H {{ tag }}_col ;;
    {{ dot(0, first) }} {% if first %}; INC LR7 1{% elif not last %}; DEC LR13 1{% endif %} {% if not first and not last %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15{% endif %} ;;
    {% if first and not last %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; DEC LR13 1 ; INC LR8 1 ;;
    {% endif %}
    {{ dot(1, first) }} ;
    {% if last %}
    {% if first %}INC LR8 1 ;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.control }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;
    B store_done ;;
    {% else %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; SET LR9 LR14 ;;
    LD.MULT R0 LR9 {{ cr.panel }} ; BGT.S LR13 CR1 more_chunk ;;
    {% if not first %}B last_chunk ;;{% endif %}
    {% endif %}
{% endmacro %}
    {{ dots('first', true, false) }}
    {{ dots('last', false, true) }}
    {{ dots('single', true, true) }}
store_done:
    SET LR15 CR0 ; ADD LR1 LR8 CR0 ; DEC LR5 1 ;;
    INC LR2 1 ; BGT.S LR5 CR0 query_pair ;;
    INC LR6 64 ; BLT.S LR6 {{ cr.control }}.H head ;;
    INC LR0 1 ; DEC LR4 1 ; BGT.S LR4 CR1 head_pair ;;
    ADD LR0 LR0 {{ cr.group_gap }} ; DEC LR3 1 ; BGT.S LR3 CR1 batch ;;
    HALT ;;
    {{ dots('more', false, false) }}
