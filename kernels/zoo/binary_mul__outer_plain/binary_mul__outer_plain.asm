{% macro stream(tag, scale) %}
    {% macro row(ds) %}
        MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% endmacro %}
    {% macro ahead(ds) %}
        {{ row(ds) }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1
    {% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ; BNE {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H {{ tag }}_group ;;
    BEQ LR2 {{ cr.last_row }} {{ tag }}_final ;;
{{ tag }}_dense:
    {{ ahead(cr.ds_pair ~ '.H') }} ; BLT.S LR2 {{ cr.penultimate }} {{ tag }}_dense ;;
{{ tag }}_final:
    {{ row(cr.ds_pair ~ '.L') }} ; INC LR1 1 ;;
    HALT ;;
{{ tag }}_group:
    BNE {{ cr.full_chunks }} {{ cr.two }} {{ tag }}_generic ;;
    BEQ LR2 {{ cr.final_group }} {{ tag }}_last_group ;;
{{ tag }}_triple:
    {% for i in range(2) %}
    {{ ahead(cr.ds_pair ~ '.H') }} ;;
    {% endfor %}
    {{ ahead(cr.ds_pair ~ '.L') }} ; BLT.S LR2 LR4 {{ tag }}_triple ;;
{{ tag }}_last_group:
    {% for i in range(2) %}
    {{ ahead(cr.ds_pair ~ '.H') }} ;;
    {% endfor %}
    {{ row(cr.ds_pair ~ '.L') }} ; INC LR1 1 ;;
    HALT ;;
{{ tag }}_generic:
    BEQ LR3 {{ cr.full_chunks }} {{ tag }}_tail ;;
{{ tag }}_body:
    {{ ahead(cr.ds_pair ~ '.H') }} ; INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks_minus_one }} {{ tag }}_body ;;
{{ tag }}_tail:
    BEQ LR2 {{ cr.last_row }} {{ tag }}_final ;;
    {{ ahead(cr.ds_pair ~ '.L') }} ; SET LR3 CR0 ; BEQ CR0 CR0 {{ tag }}_generic ;;
{% endmacro %}
    SET LR0 CR0 ; BEQ {{ cr.qf_in0 }}.L {{ cr.attention_qf }}.L attention ;;
    {{ stream('scalar', cr.eighth) }}
attention:
    {{ stream('attn', cr.scale) }}
