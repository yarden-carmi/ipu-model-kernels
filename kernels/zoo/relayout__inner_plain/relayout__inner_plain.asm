{# Pack each channel plane, discarding the padding at the end of input rows. #}
{% set g = namespace(value=1) %}
{% for k in range(1, 129) %}
{% if in0_d3 % k == 0 and 128 % k == 0 %}{% set g.value = k %}{% endif %}
{% endfor %}
{% set period = in0_d3 // g.value %}
{% if in0_d3 % 8 == 0 and period <= 8 and 128 % in0_d3 == 0 %}
{% set block_count = in0_d2 * in0_d3 // 128 %}
{% set group_count = block_count // period %}
{% set remainder = block_count % period %}
{% set tail_count = (in0_d2 * in0_d3) % 128 %}
{% set stride = (128 // g.value) * ((in0_d3 + 127) // 128) %}
{% macro row(r, count, ds) %}
{% set start = r * 128 %}
{% if count == 128 and (start % in0_d3) % 128 == 0 and (start % in0_d3) + 128 <= in0_d3 %}
    SET LR11 LR10 ;;
{% set offset = (start // in0_d3) * ((in0_d3 + 127) // 128) + (start % in0_d3) // 128 %}
{% for i in range(offset // 255) %}    INC LR11 255 ;; {% endfor %}
    INC LR11 {{offset % 255}} ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% else %}
{% set state = namespace(prev=-1) %}
{% for j in range(count // 8) %}
{% set pos = start + j * 8 %}
{% set srcrow = (pos // in0_d3) * ((in0_d3 + 127) // 128) + (pos % in0_d3) // 128 %}
{% set src = (pos % in0_d3) % 128 %}
{% if srcrow != state.prev %}
    SET LR11 LR10 ; SET LR4 {{cr.indices0}} ; SET LR5 {{cr.indices1}} ;;
{% for i in range(srcrow // 255) %}    INC LR11 255 ;; {% endfor %}
    {% if srcrow % 255 %}INC LR11 {{srcrow % 255}} ; {% endif %}SET LR6 {{cr.indices0}} ; SET LR7 {{cr.indices1}} ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; ADDBI LRD4 {{src}} ; ADDBI LRD6 {{j * 8}} ;;
{% else %}
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% set state.prev = srcrow %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane_fast:
{% if group_count %}
    SET LR3 CR0 ; SET LR14 CR0 ;;
{% for i in range(group_count // 255) %}    INC LR14 255 ;; {% endfor %}
    INC LR14 {{group_count % 255}} ;;
group_fast:
{% for r in range(period) %}{{row(r, 128, cr.full_ds)}}{% endfor %}
{% for i in range(stride // 255) %}    INC LR10 255 ;; {% endfor %}
    INC LR10 {{stride % 255}} ; INC LR3 1 ;; BLT.S LR3 LR14 group_fast ;;
{% endif %}
{% for r in range(remainder) %}{{row(r, 128, cr.full_ds)}}{% endfor %}
{% if tail_count %}{{row(remainder, tail_count, cr.tail)}}{% endif %}
{% if remainder or tail_count %}
{% set rem_step = ((remainder * 128 + tail_count + in0_d3 - 1) // in0_d3) * ((in0_d3 + 127) // 128) %}
{% for i in range(rem_step // 255) %}    INC LR10 255 ;; {% endfor %}
    INC LR10 {{rem_step % 255}} ;;
{% endif %}
    INC LR9 1 ;; BLT.S LR9 {{cr.planes}} plane_fast ;;
    HALT ;;
{% else %}
{% macro gather(n, tag, ds) %}
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{n - 1}} ;;
gather_{{tag}}:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR5 {{cr.width}} not_end_{{tag}} ;;
    SET LR5 CR0 ; SET LR3 CR0 ; INC LR1 1 ;;
    B check_{{tag}} ;;
not_end_{{tag}}:
    BLT.S LR3 LR15 check_{{tag}} ;;
    SET LR3 CR0 ; INC LR1 1 ;;
check_{{tag}}:
    BLT.S LR4 LR6 gather_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR15 CR0 ; DEC LR2 1 ;;
    INC LR15 128 ;;
plane:
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
{% if in0_d3 < 128 and 128 % in0_d3 != 0 %}
{% set pack = 128 // in0_d3 %}
{% set groups = in0_d2 // pack %}
{% set rem = in0_d2 % pack %}
{% if groups %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
{% for i in range(groups // 255) %}    INC LR13 255 ;; {% endfor %}
    INC LR13 {{groups % 255}} ;;
group_slow:
    {{gather(pack * in0_d3, 'group', cr.group_ds)}}
    INC LR12 1 ;; BLT.S LR12 LR13 group_slow ;;
{% endif %}
{% if rem %}
    {{gather(rem * in0_d3, 'remainder', cr.remainder_ds)}}
{% endif %}
{% else %}
{% if in0_d2 * in0_d3 // 128 %}
full:
    {{gather(128, 'full', cr.full_ds)}}
    INC LR8 1 ;; BLT.S LR8 {{cr.blocks}} full ;;
{% endif %}
{% if (in0_d2 * in0_d3) % 128 %}
    {{gather((in0_d2 * in0_d3) % 128, 'tail', cr.tail)}}
{% endif %}
{% endif %}
    INC LR7 1 ;; BLT.S LR7 {{cr.planes}} plane ;;
    HALT ;;
{% endif %}
