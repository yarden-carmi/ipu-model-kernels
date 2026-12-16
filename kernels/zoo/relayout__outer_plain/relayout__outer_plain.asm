 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
group:
 SET LR5 CR0 ; SET LR9 {{cr.d2m1}} ;;
chunk:
 SET LR13 {{cr.last}} ; ADD LR6 LR1 LR5 ;;
 BGE.S LR9 LR13 full ;;
 SET LR13 LR9 ;;
full:
 SET LR4 CR0 ;;
row:
 SET LR7 CR0 ; SET LR8 LR6 ;;
 DEC LR7 1 ; LD.MULT R0 LR8 {{cr.in0}} ;;
gather:
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; ADD LR8 LR8 {{cr.nc}} ; LD.MULT R0 LR8 {{cr.in0}} ; INC LR7 1 ; BLT.S LR7 {{cr.gbound}} gather ;;
 MULT.EE LR4 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.ds_pair}}.H ; INC LR7 1 ;;
 ACTIVATE.QUANTIZE identity {{cr.out_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR13 row ;;
 SUB LR9 LR9 {{cr.full}} ; INC LR5 1 ; BLT.S LR5 {{cr.ncm1}} chunk ;;
 ADD LR1 LR1 {{cr.grp}} ; INC LR2 1 ; BLT.S LR2 {{cr.gm1}} group ;;
 HALT ;;
