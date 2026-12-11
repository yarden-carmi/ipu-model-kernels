{# Generate the model scalar, then multiply in the stored row order. #}
{% macro row(ds, prefetch=false, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; INC LR3 1
    {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}
    {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    BNE LR11 CR0 coeff_one ;;
    BNE LR10 CR0 coeff_eighth ;;
    MULT.VE LR0 {{ cr.scale_a }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale_b }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B coeff_store ;;
coeff_one:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B coeff_store ;;
coeff_eighth:
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
coeff_store:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR4 {{ cr.height_rows }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR4 2 ; BEQ {{ cr.height_rows }} CR1 single_chunk ;;
full_rows:
    {{ row(cr.full ~ '.L', true, 'BLT.S LR1 LR4 full_rows') }}
    BEQ LR1 {{ cr.stream_last }} last ;;
    {{ row(cr.stream_ds ~ '.L', true) }}
    ADD LR4 LR4 {{ cr.height_rows }} ; B full_rows ;;
single_chunk:
    BEQ LR1 {{ cr.stream_last }} last ;;
    {{ row(cr.stream_ds ~ '.L', true, 'B single_chunk') }}
last:
    {{ row(cr.stream_ds ~ '.L', false, 'HALT') }}
