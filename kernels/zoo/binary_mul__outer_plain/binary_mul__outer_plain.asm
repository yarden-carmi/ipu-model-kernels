{% if in0_d2 == 512 and in0_d3 == 2 and in0_d1 == 1 and in0_d0 == 1 %}
{% macro double_row() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SUB LR2 LR0 CR1 ;;
{% for i in range(in0_d0 * in0_d1 * in0_d3 * ((in0_d2 + 127) // 128)) %}
    {{ double_row() }}
{% endfor %}
    HALT ;;
{% else %}
{% macro row(ds, last=false, tag='') %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H alt_{{ tag }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if last %}; ADD LR15 LR4 CR1{% endif %} ; BEQ CR0 CR0 store_{{ tag }} ;;
alt_{{ tag }}:
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if last %}; ADD LR15 LR4 CR1{% endif %} ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
store_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ 'LR15' if last else 'LR4' }} ; {% if last %}ADD LR4 LR4 {{ cr.gap_step }} ; INC LR6 1 ; BLT.S LR6 LR12 two_chunks{% else %}INC LR4 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SUB LR10 LR0 CR1 ; SET LR11 {{ cr.chunks }} ; SET LR12 {{ cr.width }} ;;
    SET LR13 {{ cr.channels }} ; DEC LR11 1 ;;
    DEC LR12 1 ; DEC LR13 1 ; DEC LR14 1 ;;
batch:
    SET LR8 CR0 ; SET LR5 LR10 ;;
channel:
    SET LR6 CR0 ; SET LR4 LR5 ;;
    SET LR7 CR1 ;;
    INC LR7 1 ;;
    BEQ LR7 {{ cr.chunks }} two_chunks ;;
pixel:
    SET LR7 CR1 ;;
    BEQ LR7 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', tag='chunk') }}
    INC LR7 1 ; BLT.S LR7 LR11 chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L', tag='tail') }}
    ADD LR4 LR4 {{ cr.gap }} ; INC LR6 1 ; BLT.S LR6 LR12 pixel ;;
    BEQ CR0 CR0 channel_end ;;
two_chunks:
    {{ row(cr.ds_pair ~ '.H', tag='two') }}
    {{ row(cr.ds_pair ~ '.L', true, 'last') }}
channel_end:
    ADD LR5 LR5 {{ cr.chunks }} ; INC LR8 1 ; BLT.S LR8 LR13 channel ;;
    ADD LR10 LR10 {{ cr.batch_stride }} ; INC LR9 1 ; BLT.S LR9 LR14 batch ;;
    HALT ;;
{% endif %}
