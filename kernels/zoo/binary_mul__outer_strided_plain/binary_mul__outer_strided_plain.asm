{# out[b,y,z] = in0[b, F*(y*Z+z)] * in1[b,z] in lanes=1 layouts for all tensors.
   LR writes run before LOAD/MULT/AAQ in a word; only the branch sees the old
   value. Invariants at a y word's start: cyclic slot holds in0(y,z), R0 holds
   in1(z), LR1 = row(y,z), LR3 = outrow(y,z) - step-to-next-y. The word's LR
   ops move LR1 to the next in0 row to load and LR3 to the current out row.
   Outer plane, then z (runtime), then y unrolled (<=32). in1 row for z is
   held in R0 across all y. One extra word per z loads the next in1 row and
   resets LR3 to the next z's y0-minus-step. #}
{% set Y = out0_d2 %}
{% set plane_delta = in0_d2 - (in0_d2 // out0_d2) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% if Y == 1 %}
    SUB LR3 LR3 CR1 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% else %}
    SUB LR3 LR3 {{ cr.zcnt }} ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ;;
zbody:
{% for y in range(Y) %}
{% if Y == 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.in0_last_delta }} ; INC LR3 1 ;;
{% elif y < Y - 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.ystep }} ; ADD LR3 LR3 {{ cr.zcnt }} ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_out }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SUB LR1 LR1 {{ cr.in0_last_delta }} ; ADD LR3 LR3 {{ cr.zcnt }} ;;
{% endif %}
{% endfor %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 1 ; SUB LR3 LR3 {{ cr.out_reset }} ; INC LR4 1 ; BLT.S LR4 {{ cr.zlimit }} zbody ;;
{% if plane_delta >= 0 %}
    ADD LR1 LR1 {{ cr.plane_in0_abs }} ; ADD LR3 LR3 {{ cr.plane_out_delta }} ; INC LR5 1 ; BLT.S LR5 LR15 plane_start ;;
{% else %}
    SUB LR1 LR1 {{ cr.plane_in0_abs }} ; ADD LR3 LR3 {{ cr.plane_out_delta }} ; INC LR5 1 ; BLT.S LR5 LR15 plane_start ;;
{% endif %}
    HALT ;;
plane_start:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; B zbody ;;
