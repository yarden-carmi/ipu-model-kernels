{# Each group contains 64 positions packed with the batch dimension. #}
{% macro group(n, tag) %}
{% if in0_d0 == 1 %}
    SET LR3 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR3 1 {% if n > 1 %}; INC LR14 {{n - 1}}{% endif %} ;;
gather_{{tag}}:
    INC LR8 1 ; INC LR3 1 ; INC LR1 1 ; MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L {% if n > 1 %}; BLT.S LR1 LR14 gather_{{tag}}{% endif %} ;;
    ADD LR6 LR6 {{cr.group_step}} ;;
{% else %}
    SET LR7 LR6 ; SET LR3 LR11 ; SET LR1 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    {% if n > 1 %}DEC LR1 1 ; SET LR14 CR0 ;;
    {% if n > 2 %}INC LR14 {{n - 2}} ;;{% endif %}
gather_{{tag}}:
    INC LR8 1 ; MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR1 1 ;;
    ADD LR3 LR3 {{cr.step}} ;;
normalize_{{tag}}:
    BLT.S LR3 {{cr.v128}} ready_{{tag}} ;;
    SUB LR3 LR3 {{cr.v128}} ; INC LR7 1 ;;
    BGE.S LR3 {{cr.v128}} normalize_{{tag}} ;;
ready_{{tag}}:
    LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR1 LR14 gather_{{tag}} ;;
    {% endif %}
    INC LR8 1 ; MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; ADD LR6 LR6 {{cr.group_step}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR5 CR0 ; SET LR13 LR10 ;;
channel:
    SET LR6 LR13 ;;
{% if in0_d1 // 128 %}
    SET LR15 CR0 ;;
chunks:
    SET LR8 CR0 ;; DEC LR8 1 ;;
    {{group(64, 'fulla')}}
    {{group(64, 'fullb')}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR15 1 {% if in0_d1 // 128 > 1 %}; BLT.S LR15 {{cr.chunk_limit}} chunks{% endif %} ;;
{% endif %}
{% if in0_d1 % 128 %}
    SET LR8 CR0 ;; DEC LR8 1 ;;
    {{group([64, in0_d1 % 128] | min, 'taila')}}
    {% if in0_d1 % 128 > 64 %}{{group(in0_d1 % 128 - 64, 'tailb')}}{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
    ADD LR13 LR13 {{cr.channel_step}} ; INC LR5 1 ; BLT.S LR5 {{cr.limit}} channel ;;
    INC LR11 1 ; INC LR4 1 ;;
    BLT.S LR11 {{cr.v128}} batch_next ;;
    SET LR11 CR0 ; INC LR10 1 ;;
batch_next:
    BLT.S LR4 {{cr.batch_limit}} batch ;;
    HALT ;;
