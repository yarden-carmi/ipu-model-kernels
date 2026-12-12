{# The neighbouring layouts require different lane axes. Gather one output row
   from successive input rows; LR5 also counts the output features. #}
{% macro gather(n, bound, ds, tag, end='') %}
    SUB LR8 LR0 CR1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ;;
{% if n > 1 %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.in0}} ; BLT.S LR8 {{bound}} {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; {{end}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SUB LR7 LR0 CR1 ;;
plane:
    SET LR5 CR0 ;;
feature:
    SUB LR6 LR3 CR1{% if in0_d2 // 128 > 32 %} ; SET LR9 CR0{% endif %} ;;
{% if 1 <= in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}
    {{gather(128, cr.full_bound, cr.ds_pair ~ '.L', 'gather_full_' ~ i)}}
{% endfor %}
{% elif in0_d2 >= 128 %}
chunk:
    {{gather(128, cr.full_bound, cr.ds_pair ~ '.L', 'gather_full', 'INC LR9 1 ; BLT.S LR9 ' ~ cr.full_chunks ~ ' chunk')}}
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, cr.tail_bound, cr.tail_ds ~ '.L', 'gather_tail')}}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{cr.width_bound}} feature ;;
    ADD LR3 LR3 {{cr.plane_stride}} ; INC LR1 1 ; BLT.S LR1 {{cr.planes}} plane ;;
    HALT ;;
