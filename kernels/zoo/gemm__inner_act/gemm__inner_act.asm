{# A scalar input lane is multiplied by broadcast coefficient digits and
   accumulated directly into its destination spatial lane. #}
{% macro load_coeff() %}
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1
{% endmacro %}
{% macro init_bias() %}
{% if bias %}
    SET LR4 LR13 ;;
    DEC LR4 1 ;;
{% for i in range(0, k * 3, 255) %}
    INC LR4 {{ [255, k * 3 - i] | min }} ;;
{% endfor %}
    {{ load_coeff() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_coeff() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_coeff() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% endmacro %}
{% macro group(tag, slots, repetitions) %}
{% if repetitions %}
    SET LR9 {{ cr.groups }} ;;
{{ tag }}_group:
{% endif %}
    SET LR6 CR0 ;;
    {{ init_bias() }}
    SET LR15 CR0 ;;
{{ tag }}_slot:
    SET LR12 LR11 ; SET LR7 CR0 ;;
{{ tag }}_pixel:
    SET LR2 LR12 ; SET LR4 LR13 ; SET LR14 CR0 ;;
    DEC LR4 1 ;;
{{ tag }}_tap:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ load_coeff() }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.H ; {{ load_coeff() }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.H ; {{ load_coeff() }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.H ; ADD LR2 LR2 {{ cr.plane }} ; INC LR14 1 ; BLT.S LR14 {{ cr.k_end }} {{ tag }}_tap ;;
    INC LR6 1 ; ADD LR12 LR12 {{ cr.width_rows }} ; INC LR7 1 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    BLT.S LR6 LR3 {{ tag }}_no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR6 CR0 ;;
    {{ init_bias() }}
{{ tag }}_no_store:
    BLT.S LR7 {{ cr.height }} {{ tag }}_pixel ;;
    INC.MODP2 LR10 CR1 7 ; INC LR15 1 ;;
    BNE LR10 CR0 {{ tag }}_same_chunk ;;
    INC LR11 1 ;;
{{ tag }}_same_chunk:
    SET LR3 CR0 ;;
    INC LR3 {{ slots }} ;;
    BLT.S LR15 LR3 {{ tag }}_slot ;;
    BEQ LR6 CR0 {{ tag }}_no_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tails }}.{{ 'L' if repetitions else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{{ tag }}_no_tail:
{% if not repetitions %}
    SET LR7 {{ cr.channel_last }}.H ;;
    BEQ LR7 CR0 {{ tag }}_pad_done ;;
{{ tag }}_pad:
    ACTIVATE.QUANTIZE {{ act_out0 }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_pad ;;
{{ tag }}_pad_done:
{% endif %}
{% if repetitions %}
    DEC LR9 1 ; BNE LR9 CR1 {{ tag }}_group ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; DEC LR5 1 ;;
channel:
    SET LR10 CR0 ; SET LR11 CR0 ;;
{% if out0_d3 // 4 %}
    {{ group('normal', 4, true) }}
{% endif %}
{% if out0_d3 % 4 %}
    {{ group('last', out0_d3 % 4, false) }}
{% endif %}
    ADD LR13 LR13 {{ cr.coeff_step }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }}.L channel ;;
    HALT ;;
