{% macro v(k,a,idx='LR0') %}
MULT.VE {{idx}} {{k}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.{{a}}
{% endmacro %}
{% macro store(a,off) %}
ACTIVATE.QUANTIZE {{a}} {{cr.full}}.L {{cr.qf_in0}}.L {{cr.s0}} {{off}}
{% endmacro %}
INC LR6 1 ; INC LR7 2 ; INC LR8 3 ;;
INC LR9 4 ; INC LR10 128 ;;
{{v('CR0','ADD.FIRST')}} ; {{store('exp2','LR9')}} ;;
packed:
SET LR4 LR0 ; SET LR2 LR0 ; SET LR15 LR0 ;;
INC LR2 8 ; INC LR15 9 ;;
denom:
LD.MULT R0 LR11 {{cr.in1}} ;;
MULT.EE LR0 {{cr.factor}} 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; {{store(act_s0,'LR2')}} ;;
LD.MULT R1 LR2 {{cr.s0}} ;;
LD.MULT R0 LR9 {{cr.s0}} ;;
{% for a,off in [('ADD.FIRST','LR6'),('SUB.FIRST','LR7')] %}
{{v('CR1',a,'LR10')}} ;;
{{v(cr.zero_threshold,'SUB')}} ; {{store('relu',off)}} ;;
{% endfor %}
LD.MULT R0 LR6 {{cr.s0}} ;;
{{v('CR1','ADD.FIRST')}} ; LD.MULT R0 LR7 {{cr.s0}} ;;
{{v('CR1','SUB')}} ; {{store('identity','LR15')}} ;;
LD.MULT R0 LR6 {{cr.s0}} ;;
{{v(cr.sanitize,'SUB.FIRST')}} ; LD.MULT R0 LR7 {{cr.s0}} ;;
{{v(cr.sanitize,'ADD')}} ;;
{{v('CR1','ADD','LR10')}} ; {{store('identity','LR2')}} ;;
INC LR2 2 ; INC LR15 2 ; INC LR11 1 ;;
INC LR4 1 ;;
BLT.S LR4 LR14 denom ;;

SET LR15 LR11 ; SET LR4 LR0 ; SET LR5 LR0 ;;
SET LR2 LR0 ; SET LR11 LR0 ;;
INC LR2 9 ;;
flag:
LD.MULT R0 LR2 {{cr.s0}} ;;
MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD4 7 ;;
ADDBI LRD4 1 ; INC LR2 2 ; INC LR11 1 ;;
BLT.S LR11 LR14 flag ;;
{{store('identity','LR8')}} ;;
LD.MULT R0 LR8 {{cr.s0}} ;;
{{v(cr.gain,'ADD.FIRST')}} ; {{store('identity','LR8')}} ;;

SET LR1 LR3 ; SET LR11 LR0 ;;
DEC LR14 2 ;;
channel:
LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
SET LR4 LR0 ; SET LR5 LR0 ; SET LR2 LR0 ;;
SET LR10 LR0 ;;
INC LR2 8 ;;
LD.MULT R1 LR2 {{cr.s0}} ;;
lane:
MULT.RC.VV LR10 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD4 7 ; INC LR2 2 ;;
LD.MULT R1 LR2 {{cr.s0}} ; ADDBI LRD4 1 ; INC LR10 1 ; BLT.S LR10 LR14 lane ;;
MULT.RC.VV LR10 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD0 LRD4 7 ;;
{{store('identity','LR0')}} ;;
{% for a,off in [('SUB.FIRST','LR6'),('ADD.FIRST','LR7')] %}
MULT.RC.VE LR0 {{cr.neg_cap}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.{{a}} ; {{store('relu6',off)}} ;;
{% endfor %}
LD.MULT R0 LR6 {{cr.s0}} ;;
{{v('CR1','ADD.FIRST')}} ; LD.MULT R0 LR7 {{cr.s0}} ;;
{{v('CR1','SUB')}} ; {{store('identity','LR6')}} ;;
LD.MULT.CYCLIC LR6 {{cr.s0}} LR0 ;;
SET LR10 LR0 ;;
INC LR10 128 ;;
LD.MULT.CYCLIC LR0 {{cr.s0}} LR10 ;;
LD.MULT R0 LR9 {{cr.s0}} ;;
{% for a,off in [('ADD.FIRST','LR6'),('SUB.FIRST','LR7')] %}
MULT.RC.VE LR10 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.{{a}} ; {{store('relu',off)}} ;;
{% endfor %}
LD.MULT R1 LR9 {{cr.s0}} ;;
{% for off in ['LR6','LR7'] %}
LD.MULT R0 {{off}} {{cr.s0}} ;;
{{v('CR1','SUB.FIRST')}} ;;
{{v(cr.neg_limit,'MAX','LR10')}} ; {{store('identity',off)}} ;;
{% endfor %}
LD.MULT R0 LR6 {{cr.s0}} ;;
{{v(cr.factor,'SUB.FIRST')}} ; LD.MULT R0 LR7 {{cr.s0}} ;;
{{v(cr.factor,'ADD')}} ; LD.MULT R0 LR8 {{cr.s0}} ;;
MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
ADD LR1 LR1 LR12 ; INC LR11 1 ;;
BLT.S LR11 LR13 channel ;;
INC LR14 2 ;;
INC LR3 1 ;;
SET LR11 LR15 ; SET LR10 LR0 ;;
INC LR10 128 ;;
BLT.S LR3 LR12 packed ;;
HALT ;;
