{# A and RHS rows both run along K. Keep the query in a cyclic slot
   while streaming columns into the current output row. #}
{% set act = act_out0 | default('identity') %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1{% endmacro %}
{% macro mac(half, first) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ cr.ds }}.{{ half }} ; INC LR11 1 ;
{% endmacro %}
{% macro chunk(tag, half, first, next) %}
{{ tag }}:
    SUB LR10 LR9 LR1 ; SET LR11 LR7 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    ADD LR10 LR10 LR12 ; DEC LR11 1 ;;
    LD.MULT R0 LR10 {{ cr.rhs }} ; BLT.S LR13 LR11 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ mac(half, first) }} LD.MULT R0 LR10 {{ cr.rhs }} ; ADD LR10 LR10 {{ cr.btiles }} ; BLT.S LR11 LR13 {{ tag }}_loop ;;
{{ tag }}_last:
    {{ mac(half, first) }} INC LR9 1 ; {% if next %} B {{ next }} {% endif %} ;;
{% endmacro %}

    DEC LR3 1 ;;
batch:
    {{ num('LR5',in0_d1) }}
head:
    {{ num('LR6',m) }}
group:
    SET LR15 CR0 ; ADD LR14 LR3 {{ cr.ostep }} ; SET LR7 CR0 ;;
    INC LR15 9 ;;
item:
    {{ num('LR8',n) }}
    SET LR12 LR2 ;;
segment:
    ADD LR13 LR7 LR8 ; SET LR9 LR1 ;;
    BLT.S LR13 {{ cr.limits }}.H segment_bound ;;
    SET LR13 {{ cr.limits }}.H ;;
segment_bound:
    SUB LR8 LR8 LR13 ;;
    ADD LR8 LR8 LR7 ; DEC LR13 3 ;;
{% if k <= 128 %}
    {{ chunk('initial_tail','H',true,'segment_done') }}
{% elif (k-1)//128 < 32 %}
    {% for i in range((k-1)//128 + 1) %}
    {% set last = i == (k-1)//128 %}
    {{ chunk('k_' ~ i, 'H' if last else 'L', i == 0, '') }}
    {% endfor %}
{% else %}
    {{ chunk('initial','L',true,'more') }}
more:
    SUB LR10 LR9 LR1 ;;
    BEQ LR10 {{ cr.limits }}.L final_chunk ;;
    {{ chunk('middle','L',false,'more') }}
    {{ chunk('final_chunk','H',false,'segment_done') }}
{% endif %}
segment_done:
    INC LR13 3 ;;
    SET LR7 LR13 ; BNE LR13 {{ cr.limits }}.H item_done ;;
    {{ store(cr.ds ~ '.L') }} ; SET LR7 CR0 ;;
    BEQ LR8 CR0 item_done ;;
    SUB LR9 LR9 LR1 ;;
    SUB LR12 LR10 LR9 ;;
    INC LR12 1 ; ADD LR12 LR12 {{ cr.btiles }} ; B segment ;;
item_done:
    ADD LR1 LR1 {{ cr.atiles }} ; DEC LR6 1 ; DEC LR15 1 ;;
    BEQ LR6 CR0 end_head ;;
    BNE LR15 CR0 item ;;
    BEQ LR7 CR0 pad_next_group ;;
    {{ store(cr.tail_ds ~ '.L') }} ; B pad_next_group ;;
end_head:
    BEQ LR7 CR0 pad_end_head ;;
    {{ store(cr.tail_ds ~ '.H') }} ;;
{% macro padding(tag, next) %}
{{ tag }}:
    BEQ LR3 LR14 {{ next }} ;;
{{ tag }}_loop:
    {# The row-width half (128) has zero active lanes as a store DS. #}
    {{ store(cr.limits ~ '.H') }} ;;
    BNE LR3 LR14 {{ tag }}_loop ;;
    B {{ next }} ;;
{% endmacro %}
    {{ padding('pad_end_head','next_head') }}
    {{ padding('pad_next_group','group') }}
next_head:
    ADD LR2 LR2 {{ cr.headstep }} ; DEC LR5 1 ;;
    BNE LR5 CR0 head ;;
    ADD LR2 LR2 {{ cr.b_groupskip }} ; DEC LR4 1 ;;
    BNE LR4 CR0 batch ;;
    HALT ;;
