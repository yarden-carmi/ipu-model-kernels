{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H alt ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if in0_d3 != 2 %}; BEQ CR0 CR0 store{% endif %} ;;
    {% if in0_d3 == 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ CR0 CR0 store ;;
    {% endif %}
alt:
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ;;
{% endmacro %}
{% if in0_d0 == 1 and in0_d3 == 1500 %}
    BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H generic ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
fast_loop:
    {% for i in range(12) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ 'L' if i == 11 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 {% if i == 11 %}; INC LR3 1 ; BLT.S LR3 LR15 fast_loop{% endif %} ;;
    {% endfor %}
    {% for i in range(12) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ 'L' if i == 11 else 'H' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if i != 11 %}; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% else %}; HALT{% endif %} ;;
    {% endfor %}
generic:
{% endif %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SUB LR10 LR0 CR1 ; DEC LR14 1 ; SET LR12 {{ cr.width }} ;;
    SET LR13 {{ cr.channels }} ; DEC LR12 1 ;;
    DEC LR13 1 ;;
batch:
    SET LR8 CR0 ; SET LR5 LR10 ;;
channel:
    SET LR6 CR0 ; SET LR4 LR5 ;;
pixel:
    SET LR7 CR1 ;;
    BEQ LR7 {{ cr.chunks }} tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H alt_full ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST {% if in0_d3 != 2 %}; BEQ CR0 CR0 store_full{% endif %} ;;
    {% if in0_d3 == 2 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; BEQ CR0 CR0 store_full ;;
    {% endif %}
alt_full:
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 LR12 pixel ;;
    ADD LR5 LR5 {{ cr.gap_step }} ; INC LR8 1 ; BLT.S LR8 LR13 channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; INC LR9 1 ; BLT.S LR9 LR14 batch ;;
    HALT ;;
