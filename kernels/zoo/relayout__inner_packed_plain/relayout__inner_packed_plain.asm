{# Gather channels for each spatial position, from the packed input planes. #}
{% macro channels(count, ds, tag) %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR5 {{cr.in0}} ;;
{% if count > 1 %}
    {% if count == 128 %}SET LR11 CR0 ;; INC LR11 126 ;;{% endif %}
channel_{{tag}}:
    MULT.EE LR2 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.one}}.L ; INC LR3 1 ; ADD LR5 LR5 {{cr.plane_stride}} ; INC LR4 1 ; LD.MULT R0 LR5 {{cr.in0}} {% if count > 2 %}; BLT.S LR4 {{'LR11' if count == 128 else cr.tail_count}} channel_{{tag}}{% endif %} ;;
{% endif %}
    MULT.EE LR2 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR3 {{cr.one}}.L ; INC LR3 1 ; ADD LR5 LR5 {{cr.plane_stride}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ; INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; SET LR12 CR0 ; DEC LR9 1 ;;
    INC LR12 128 ;;
batch:
    SET LR14 LR13 ; SET LR1 LR13 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR8 CR0 ;;
pixel:
    SET LR5 LR1 ;;
{% if in0_d1 // 128 %}
    SET LR10 CR0 ;;
block:
    {{channels(128, cr.full_ds, 'full')}}
    INC LR10 1 ;;
    {% if in0_d1 // 128 > 1 %}
    SET LR11 CR0 ;; {% for i in range(23, -1, -1) %}{% if in0_d1 // 128 >= 2**i %}{% if in0_d1 // 128 >= 2**(i+1) %}ADD LR11 LR11 LR11 ;;{% endif %}{% if (in0_d1 // 128 // 2**i) % 2 %}INC LR11 1 ;;{% endif %}{% endif %}{% endfor %}
    BLT.S LR10 LR11 block ;;
    {% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{channels(in0_d1 % 128, cr.tail, 'tail')}}
{% endif %}
    INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR2 LR12 lane_ok ;;
    SET LR2 CR0 ; INC LR1 1 ;;
lane_ok:
    BLT.S LR8 {{cr.width}} pixel ;;
    INC LR6 1 ; INC LR7 1 ;;
{% if in0_d2 > 9 %}
    SET LR11 CR0 ;; INC LR11 9 ;;
    BLT.S LR7 LR11 group_ok ;;
    SET LR7 CR0 ; ADD LR14 LR14 {{cr.input_stride}} ; SET LR2 CR0 ;;
    SET LR1 LR14 ;;
group_ok:
{% endif %}
    BLT.S LR6 {{cr.height}} row ;;
    ADD LR13 LR13 {{cr.batch_stride}} ; INC LR15 1 ;;
    BLT.S LR15 {{cr.batches}} batch ;;
    HALT ;;
