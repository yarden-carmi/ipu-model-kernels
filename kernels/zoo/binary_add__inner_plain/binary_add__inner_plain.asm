{# Gather the transposed second operand directly into the output accumulator. #}
{% set stride = ((in1_d1 + 63) // 64) * ((in1_d0 * 64 + 127) // 128) %}
{% set group = (in1_d0 * 64 + 127) // 128 %}
{% set chunks = (in0_d2 + 127) // 128 %}
    SET LR13 CR0 ; SET LR12 CR0 ; SET LR11 CR0 ;;
batch:
    SET LR9 LR12 ; SET LR8 LR12 ; SET LR3 LR13 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
row:
    SET LR10 LR8 ; SET LR15 CR0 ;;
{% for c in range(2) %}
{% if (c == 0 and in0_d2 >= 128) or (c == 1 and in0_d2 % 128 != 0) %}
{% set unroll = c == 0 and 1 < in0_d2 // 128 <= 32 %}
{% for k in range(in0_d2 // 128 if unroll else 1) %}
{% if c == 0 %}
{% if not unroll %}
chunk:
{% endif %}
{% endif %}
    SET LR5 LR10 ; SET LR4 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR4 1 ;;
gather{{ c }}_{{ k }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; INC LR5 {{ stride }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; BLT.S LR4 {% if c == 0 %}{{ cr.gather_end }}{% else %}LR6{% endif %} gather{{ c }}_{{ k }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR5 LR1 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if c == 0 %}{{ cr.full }}.L{% else %}{{ cr.tail }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if c == 0 %}
{% if unroll and (not loop.last or in0_d2 % 128) %}
    ADD LR10 LR10 LR2 ;;
{% elif not unroll and chunks > 1 %}
    INC LR15 1 ; ADD LR10 LR10 LR2 ; BLT.S LR15 {{ cr.full_chunks }} chunk ;;
{% endif %}
{% if in0_d2 % 128 == 0 and loop.last %}
    B row_done ;;
{% endif %}
{% endif %}
{% endfor %}
{% endif %}
{% endfor %}
row_done:
    INC LR7 1 ; INC LR14 2 ; BLT.S LR7 {{ cr.row_count }} row_next ;;
    INC LR11 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.lanes }} batch_check ;;
    SET LR13 CR0 ; INC LR12 1 ;;
batch_check:
    BLT.S LR11 {{ cr.batch_count }} batch ;;
    HALT ;;
row_next:
    BLT.S LR14 {{ cr.lanes }} same_group ;;
    SET LR14 CR0 ; INC LR9 {{ group }} ; SET LR3 LR13 ;;
    SET LR8 LR9 ; B row ;;
same_group:
    INC LR8 {{ in1_d0 // 128 }} ; INC LR3 {{ in1_d0 % 128 }} ;;
    BLT.S LR3 {{ cr.lanes }} lane_ok ;;
    DEC LR3 128 ; INC LR8 1 ; B row ;;
lane_ok:
    B row ;;
