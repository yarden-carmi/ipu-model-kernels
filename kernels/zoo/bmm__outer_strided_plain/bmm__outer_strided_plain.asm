{# Each query feature is a row in the stored flattening. Keep it resident
   across the key tile, gathering each RHS head scalar into its output lane. #}
{% macro columns(tag, first, count) %}
    SET LR9 {{ count }} ; SET LR10 LR6 ; SET LR11 LR0 ;;
    ADD LR10 LR10 LR12 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; DEC LR11 1 ;;
    DEC LR9 1 ; BEQ LR9 CR1 {{ tag }}_last ;;
{{ tag }}:
    MULT.RC.VE LR14 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ cr.group_and_one }}.H ; INC LR11 1 ; ADD LR10 LR10 {{ cr.k }} ; LD.MULT R0 LR10 {{ cr.in1 }} ; DEC LR9 1 ; BNE LR9 CR1 {{ tag }} ;;
{{ tag }}_last:
    MULT.RC.VE LR14 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR11 {{ cr.group_and_one }}.H ; INC LR11 1 ; INC LR12 1 ;;
{% endmacro %}
{% macro tile(tag, count, ds) %}
    SET LR12 CR0 ; SET LR8 {{ cr.k }} ; SET LR7 LR4 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    {{ columns(tag ~ '_first', true, count) }}
{% if k > 1 %}
    DEC LR8 1 ;;
{{ tag }}_feature:
    INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    {{ columns(tag ~ '_add', false, count) }}
    DEC LR8 1 ; BNE LR8 CR1 {{ tag }}_feature ;;
{% endif %}
    INC LR3 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR13 {{ cr.b }} ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
group:
    SET LR5 CR0 ; SET LR15 {{ cr.group_and_one }}.L ;;
head:
    SET LR1 {{ cr.m }} ;;
row:
    SET LR6 LR2 ;;
{% if n > 128 %}
full_tile:
    {{ tile('full', cr.counts ~ '.L', 'L') }}
    ADD LR6 LR6 {{ cr.tilestep }} ; ADD LR12 LR2 {{ cr.bstride }} ;;
    ADD LR7 LR6 {{ cr.tilestep }} ;;
    BLT.S LR7 LR12 full_tile ;;
{% endif %}
    {{ tile('tail', cr.counts ~ '.H', 'H') }}
    ADD LR4 LR4 {{ cr.k }} ; DEC LR1 1 ; BNE LR1 CR1 row ;;
    DEC LR13 1 ; BEQ LR13 CR1 done ;;
    DEC LR15 1 ; BEQ LR15 CR1 next_group ;;
    INC LR5 1 ; B head ;;
next_group:
    ADD LR2 LR2 {{ cr.bstride }} ; INC LR14 1 ; SET LR4 CR0 ; B group ;;
done:
    HALT ;;
