{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro product(slot, first=false, last=false) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; {{ 'AGG.SUM.FIRST' if first else 'AGG.SUM' }} LR3 {{ full }}{% if not last %} ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1{% endif %} ;;
{% endmacro %}
{% macro taprow(last=false) %}
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ;;
 {{ product('LR12') }}
 {{ product('LR12', last=last) }}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
 SET LR13 CR0 ;;
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR9 128 ; INC LR10 255 ; INC LR11 255 ;;
 INC LR10 1 ; INC LR11 129 ;;
 LD.MULT.CYCLIC LR0 {{ cr.weights }} LR11 ;;
 SET LR7 CR1 ;;
 LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
 row:
 SET LR2 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
 SET LR14 CR0 ; SET LR15 CR0 ;;
 INC LR5 1 ; INC LR15 127 ;;
 pixel:
 SET LR12 LR15 ;;
 BEQ LR8 CR0 even_pixel ;;
 INC LR12 2 ;;
 even_pixel:
 SET LR3 CR0 ; SET LR4 LR13 ;;
 channel:
 LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
 {{ product('LR11', true) }}
 {{ product('LR11') }}
 SET LR7 LR4 ;;
 DEC LR7 1 ;;
 BEQ LR1 CR0 top_zero ;;
 {{ taprow() }}
 B top_ready ;;
 top_zero:
 SET LR7 CR1 ;;
 LD.MULT.CYCLIC LR7 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR7 {{ cr.weights }} LR9 ;;
 {{ product('LR12') }}
 {{ product('LR12') }}
 top_ready:
 SET LR7 LR4 ;;
 {{ taprow() }}
 INC LR7 1 ;;
 {{ taprow(true) }}
 ADD LR4 LR4 {{ cr.height }} ; INC LR3 1 ;;
 BLT.S LR3 {{ cr.channels }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 INC LR6 1 ; INC LR2 1 ;;
 BEQ LR8 CR0 rewind_weights ;;
 SET LR8 CR0 ; INC LR14 1 ;;
 SET LR7 CR0 ;;
 INC LR7 4 ;;
 BLT.S LR14 LR7 pixel_next ;;
 SET LR14 CR0 ; SET LR5 CR0 ; INC LR15 16 ;;
 INC LR5 1 ; B pixel_next ;;
 rewind_weights:
 INC LR8 1 ; DEC LR5 255 ;;
 DEC LR5 255 ;;
 DEC LR5 {{ cout * 8 - 510 }} ;;
 pixel_next:
 BLT.S LR2 {{ cr.out_width }} pixel ;;
 INC LR13 2 ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.out_height }} row ;;
 HALT ;;
