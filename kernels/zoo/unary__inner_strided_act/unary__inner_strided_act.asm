    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ;;
    INC LR7 1 ;;
{% for i in range(24) %}
    ADD LR7 LR7 LR7 ;;
{% endfor %}
batch:
{% for block in range((in0_d2 + 127) // 128) %}
    SET LR9 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ [128, in0_d2 - block * 128] | min }} ;;
col_{{ block }}:
{% for chunk in range((in0_d1 + 127) // 128) %}
    SET LR5 LR1 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    SUB LR11 LR11 LR7 ;;
    {% for n in range(chunk * ((in0_d2 + 127) // 128)) %}INC LR5 128 ;;{% endfor %}
    SET LR4 CR0 ;;
    INC LR4 {{ ([128, in0_d1 - chunk * 128] | min) - 2 if [128, in0_d1 - chunk * 128] | min > 1 else 0 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    {% if [128, in0_d1 - chunk * 128] | min > 1 %}
gather_{{ block }}_{{ chunk }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR11 LR11 LR7 ; INC LR6 1 ; INC LR5 {{ (in0_d2 + 127) // 128 }} ; BLT.S LR6 LR4 gather_{{ block }}_{{ chunk }} ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR11 LR11 LR7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_ds }}.{{ 'H' if chunk == (in0_d1 + 127) // 128 - 1 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    INC LR12 1 ;;
{% endfor %}
    ADD LR9 LR9 LR7 ; INC LR13 1 ;;
    BLT.S LR13 LR15 col_{{ block }} ;;
    INC LR1 1 ;;
{% endfor %}
    {% set advance = (in0_d1 - 1) * ((in0_d2 + 127) // 128) %}
    {% for n in range(advance // 128) %}INC LR1 128 ;;{% endfor %}
    INC LR1 {{ advance % 128 }} ; INC LR14 1 ;;
    SET LR4 CR0 ;;
    INC LR4 {{ in0_d0 }} ;;
    BLT.S LR14 LR4 batch ;;
    HALT ;;
